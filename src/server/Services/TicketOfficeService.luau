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
	local owner = PlotService.GetOwner()
	local data = if owner then PlayerData.Get(owner) else nil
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
		PlotService.Notify(player, if owner then ("This is %s's zoo."):format(owner.DisplayName) else "Loading the zoo...")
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
