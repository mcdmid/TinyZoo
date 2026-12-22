--!strict
-- Smooth walking for animals, visitors and Nikki (Cam, 22 Dec: "occasionally getting lagging on
-- mobile"). Cam's screen recording showed the phone drawing 60 frames a second while the
-- animals and visitors only moved on every second or third one, in uneven steps: the server
-- moves them, and a phone only hears about it 20-30 times a second at best.
--
-- So the server now sends fewer steps (Config.MoveSendRate), and each device glides every
-- animal and visitor from where it's shown to where the server last put it.
--
-- How it knows: whenever a part's CFrame isn't the one written here last, the server has moved it.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local SmoothMoves = {}

local SNAP = 8 -- studs: further than this in one step is a jump (a new visit), so don't glide
local RANGE = 260 -- studs from the camera: further away nobody can see the difference
local LONGEST = 0.25 -- seconds: a longer gap between steps means it was standing still
local SLACK = 1.3 -- glide a bit longer than the usual gap, so a late step doesn't cause a stop

export type Mover = {
	From: CFrame,
	Goal: CFrame,
	Shown: CFrame, -- what was written here last
	T: number, -- seconds into the glide
	Length: number, -- how long the glide takes
	Gap: number, -- the usual time between steps from the server
	Heard: number, -- seconds since the last one
}

function SmoothMoves.New(at: CFrame): Mover
	return { From = at, Goal = at, Shown = at, T = 1, Length = 1, Gap = 1 / Config.MoveSendRate, Heard = LONGEST }
end

-- One frame for one mover. now: where the part is (what the server or this module put there).
-- Returns where to show it, or nil when there's nothing to do.
function SmoothMoves.Step(m: Mover, now: CFrame, dt: number): CFrame?
	m.Heard += dt
	if now ~= m.Shown then
		if (now.Position - m.Shown.Position).Magnitude > SNAP then
			m.From, m.Goal, m.Shown = now, now, now
			m.T, m.Heard = m.Length, 0
			return nil
		end
		if m.Heard < LONGEST then
			m.Gap += (m.Heard - m.Gap) * 0.15
		end
		m.From, m.Goal = m.Shown, now
		m.T, m.Length, m.Heard = 0, m.Gap * SLACK, 0
	elseif m.T >= m.Length then
		return nil
	end
	m.T = math.min(m.Length, m.T + dt)
	return if m.T >= m.Length then m.Goal else m.From:Lerp(m.Goal, m.T / m.Length)
end

local movers: { [BasePart]: Mover } = {}
local held: { [BasePart]: number } = {}

-- Something else on this device is moving the part this frame (a visitor on a swing).
function SmoothMoves.Hold(part: BasePart)
	held[part] = os.clock()
end

local function add(inst: Instance?)
	if inst and inst:IsA("BasePart") and not movers[inst] then
		movers[inst] = SmoothMoves.New(inst.CFrame)
	end
end

local function remove(inst: Instance)
	if inst:IsA("BasePart") then
		movers[inst] = nil
		held[inst] = nil
	end
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye, clock = camera.CFrame.Position, os.clock()
	for part, m in movers do
		local now = part.CFrame
		local hold = held[part]
		if hold and clock - hold > 0.1 then
			held[part] = nil
		end
		if hold or (now.Position - eye).Magnitude > RANGE then
			m.From, m.Goal, m.Shown, m.T = now, now, now, m.Length
			continue
		end
		local show = SmoothMoves.Step(m, now, dt)
		if show then
			part.CFrame = show
			m.Shown = part.CFrame -- read back, in case the engine rounds it
		end
	end
end

function SmoothMoves.Start()
	-- Animals: Workspace.ZooAnimals > PlotNAnimals > one part each (den eyes are deeper down).
	task.spawn(function()
		local root = Workspace:WaitForChild("ZooAnimals")
		local function animal(inst: Instance)
			local pen = inst.Parent
			if pen and pen.Parent == root then
				add(inst)
			end
		end
		root.DescendantAdded:Connect(animal)
		root.DescendantRemoving:Connect(remove)
		for _, inst in root:GetDescendants() do
			animal(inst)
		end
	end)
	task.spawn(function()
		local visitors = Workspace:WaitForChild("Visitors")
		visitors.ChildAdded:Connect(add)
		visitors.ChildRemoved:Connect(remove)
		for _, inst in visitors:GetChildren() do
			add(inst)
		end
	end)
	-- Nikki walks by her Root; everything else is welded to it.
	task.spawn(function()
		local keeper = Workspace:WaitForChild("Zookeeper")
		keeper.ChildAdded:Connect(function(inst)
			if inst.Name == "Root" then
				add(inst)
			end
		end)
		keeper.ChildRemoved:Connect(remove)
		add(keeper:FindFirstChild("Root"))
	end)
	RunService.RenderStepped:Connect(step)
end

return SmoothMoves
