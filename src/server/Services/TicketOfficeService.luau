--!strict
-- The ticket office at the zoo entrance. Its spot stays empty until the zoo's owner has an
-- enclosure with an animal in it (Cam: you can't buy it before then). Then a "+" marker and
-- a sign appear on its spot; buying it pops the building in and opens the gates, so visitors
-- start to arrive (VisitorService checks Data.TicketOffice).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Landmarks = require(Shared:WaitForChild("Landmarks"))
local BuildingSet = require(Shared:WaitForChild("BuildingSet"))
local Story = require(Shared:WaitForChild("Story"))
local Services = script.Parent
local AssetLibrary = require(Services:WaitForChild("AssetLibrary"))
local PlayerData = require(Services:WaitForChild("PlayerData"))
local PlotService = require(Services:WaitForChild("PlotService"))
local ZookeeperService = require(Services:WaitForChild("ZookeeperService"))

local TicketOfficeService = {}

local current: Model? = nil
type State = "Hidden" | "ForSale" | "Bought"
local shown: State? = nil -- what's built now

local function state(): State
	local data = PlotService.ZooData()
	if not data then
		return "Hidden"
	end
	if data.TicketOffice then
		return "Bought"
	end
	-- Animals only live in enclosures, so having one means both first steps are done.
	return if #data.Animals > 0 then "ForSale" else "Hidden"
end

local function parentFolder(): Instance
	-- Inside ZooPlots so the client's pop effect sees it bounce in.
	return Workspace:FindFirstChild("ZooPlots") or Workspace
end

local function sign(parent: Instance, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.Size = UDim2.new(0, 240, 0, 44)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	gui.MaxDistance = 90
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 248, 231)
	label.TextStrokeColor3 = Color3.fromRGB(92, 64, 51)
	label.TextStrokeTransparency = 0
	label.Text = text
	label.Parent = gui
	gui.Parent = parent
end

-- A cork board on the back wall of the ticket office, facing into the zoo, covered in
-- little posters, tickets and notes (Cam, 16 Dec: "bring more life to the zoo"; nothing
-- needs to be readable). cf: the middle of the board's front face, looking out.
local function corkBoard(parent: Instance, cf: CFrame)
	local rng = Random.new(7)
	local function plate(size: Vector3, at: CFrame, colour: Color3, material: Enum.Material?)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.CFrame = at
		p.Color = colour
		p.Material = material or Enum.Material.SmoothPlastic
		p.Parent = parent
		return p
	end
	local W, H = 5.2, 3.4
	local wood = Color3.fromRGB(150, 98, 60)
	-- frame and cork
	plate(Vector3.new(W + 0.5, H + 0.5, 0.25), cf * CFrame.new(0, 0, -0.125), wood, Enum.Material.Wood)
	plate(Vector3.new(W, H, 0.1), cf * CFrame.new(0, 0, 0.05), Color3.fromRGB(196, 146, 96), Enum.Material.Sand)
	-- a tiny roof over it
	plate(Vector3.new(W + 0.9, 0.25, 0.7), cf * CFrame.new(0, H / 2 + 0.4, 0.15) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(236, 120, 104))
	type Paper = { Size: Vector3, At: Vector2, Colour: Color3 }
	local papers: { Paper } = {
		-- size, position on the board, colour
		{ Size = Vector3.new(1.5, 2.0, 0.04), At = Vector2.new(-1.65, 0.35), Colour = Color3.fromRGB(126, 196, 232) }, -- zoo poster
		{ Size = Vector3.new(1.3, 1.6, 0.04), At = Vector2.new(0.05, 0.55), Colour = Color3.fromRGB(255, 214, 102) }, -- "new animal!" poster
		{ Size = Vector3.new(1.1, 0.55, 0.04), At = Vector2.new(1.65, 0.95), Colour = Color3.fromRGB(255, 160, 150) }, -- ticket
		{ Size = Vector3.new(1.1, 0.55, 0.04), At = Vector2.new(1.75, 0.25), Colour = Color3.fromRGB(150, 214, 140) }, -- ticket
		{ Size = Vector3.new(1.0, 1.0, 0.04), At = Vector2.new(1.55, -0.85), Colour = Color3.fromRGB(255, 248, 231) }, -- note
		{ Size = Vector3.new(1.4, 0.9, 0.04), At = Vector2.new(-0.1, -1.0), Colour = Color3.fromRGB(255, 248, 231) }, -- map
		{ Size = Vector3.new(0.7, 0.7, 0.04), At = Vector2.new(-1.9, -1.15), Colour = Color3.fromRGB(196, 170, 230) }, -- sticker
	}
	local pins = { Color3.fromRGB(230, 80, 80), Color3.fromRGB(80, 150, 230), Color3.fromRGB(255, 200, 60), Color3.fromRGB(110, 190, 110) }
	for i, paper in papers do
		local tilt = math.rad(rng:NextNumber(-7, 7))
		local at = cf * CFrame.new(paper.At.X, paper.At.Y, 0.12 + i * 0.004) * CFrame.Angles(0, 0, tilt)
		local sheet = plate(paper.Size, at, paper.Colour)
		-- a scribble or two (darker strips, like writing and pictures)
		local lines = math.max(1, math.floor(paper.Size.Y / 0.35) - 1)
		for l = 1, lines do
			local w = paper.Size.X * rng:NextNumber(0.45, 0.8)
			local y = paper.Size.Y / 2 - 0.3 - (l - 1) * 0.3
			plate(Vector3.new(w, 0.08, 0.02), at * CFrame.new(-paper.Size.X / 2 + 0.12 + w / 2, y, 0.03), paper.Colour:Lerp(Color3.fromRGB(92, 64, 51), 0.45))
		end
		if paper.Size.Y > 1.5 then
			-- the posters get a big round "animal" picture
			local blob = plate(Vector3.new(0.05, 0.75, 0.75), at * CFrame.new(0, -0.25, 0.04) * CFrame.Angles(0, math.rad(90), 0), paper.Colour:Lerp(Color3.new(1, 1, 1), 0.55))
			blob.Shape = Enum.PartType.Cylinder
		end
		local pin = plate(Vector3.new(0.18, 0.18, 0.18), at * CFrame.new(0, paper.Size.Y / 2 - 0.12, 0.08), pins[(i - 1) % #pins + 1])
		pin.Shape = Enum.PartType.Ball
		sheet.Name = "Paper"
	end
end

local function render(now: State, pop: boolean)
	if current then
		current:Destroy()
		current = nil
	end
	shown = now
	if now == "Hidden" then
		return
	end
	local bought = now == "Bought"
	local ground = Vector3.new(Landmarks.TicketOffice.X, Landmarks.TicketWindow.Y, Landmarks.TicketOffice.Z)
	local model = Instance.new("Model")
	model.Name = "TicketOffice"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.WorldPivot = CFrame.new(ground)

	if bought then
		-- The cosy ticket office (16 Dec redesign) when it's imported, else the old booth.
		local swap = BuildingSet.Swaps.TicketBooth
		local newer = AssetLibrary.Find(swap.Mesh)
		local template = newer or AssetLibrary.Get("TicketBooth")
		if template then
			local booth = template:Clone()
			booth.Anchored = true
			booth.CFrame = CFrame.new(Landmarks.TicketOffice) * CFrame.Angles(0, math.rad(90 * Landmarks.TicketOfficeTurn), 0)
			if newer then
				booth.CFrame *= CFrame.new(swap.Shift)
				-- The back wall (local +Z; the window faces -Z) sits just inside the roof overhang.
				local back = booth.Size.Z / 2 - 0.625
				local y = -booth.Size.Y / 2 + 4.2
				local board = Instance.new("Model")
				board.Name = "CorkBoard"
				corkBoard(board, booth.CFrame * CFrame.new(0, y, back + 0.15))
				board.Parent = model
			end
			if pop then
				booth:SetAttribute("PopAt", Workspace:GetServerTimeNow())
				booth:SetAttribute("PopFromGround", true)
			end
			booth.Parent = model
		end
		if pop then
			model:SetAttribute("PopAt", Workspace:GetServerTimeNow())
		end
	else
		local anchor = Instance.new("Part")
		anchor.Name = "PromptAnchor"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.CFrame = CFrame.new(ground + Vector3.new(0, 3, 0))
		anchor.Parent = model

		sign(anchor, ("Ticket office  ·  %d coins"):format(Config.TicketOffice.Cost))

		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = ("Ticket office (%d coins)"):format(Config.TicketOffice.Cost)
		prompt.ActionText = "Buy"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 16
		prompt.RequiresLineOfSight = false
		prompt.Parent = anchor
		prompt.Triggered:Connect(function(player)
			TicketOfficeService.Buy(player)
		end)
		if pop then
			model:SetAttribute("PopAt", Workspace:GetServerTimeNow())
		end
	end

	model.Parent = parentFolder()
	current = model
end

function TicketOfficeService.Buy(player: Player)
	local owner = PlotService.GetOwner()
	if player ~= owner then
		local name = PlotService.ZooName()
		PlotService.Notify(player, if name then ("This is %s's zoo."):format(name) else "Loading the zoo...")
		return
	end
	local data = PlayerData.Get(player)
	if not data or data.TicketOffice or #data.Animals == 0 then
		return
	end
	-- It's the step that starts the money coming in, so never let a new player get stuck:
	-- if they've spent too much, the zookeeper pays the difference.
	local cost = Config.TicketOffice.Cost
	local chippedIn = false
	if data.Coins < cost then
		cost = data.Coins
		chippedIn = true
	end
	if not PlayerData.SpendCoins(player, cost, "TicketOffice") then
		return
	end
	data.TicketOffice = true
	render("Bought", true)
	if chippedIn then
		PlotService.Notify(player, Story.ChippedIn)
	end
	task.delay(1.4, function()
		if player.Parent then
			ZookeeperService.Say(player, "TicketOffice", Story.TicketOffice)
		end
	end)
end

function TicketOfficeService.Start()
	render(state(), false)
	-- Keep it matching the zoo owner's save (owner joins/leaves, first animal arrives,
	-- Studio data reset...). The "+" marker pops in when it goes on sale.
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = state()
			if now ~= shown then
				render(now, shown == "Hidden" and now == "ForSale")
			end
		end
	end)
end

return TicketOfficeService
