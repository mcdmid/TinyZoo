--!strict
-- Christmas hats on every animal and visitor, and on Nikki (Cam, 25 Dec), until Config.Christmas.Until. Then
-- they come off by themselves, even in a game that's already running: no new version needed.
--
-- Each device puts them on itself, out of a few plain blocks welded to the model, so there's
-- nothing to import, nothing extra to send, and the hat goes wherever the animal goes. Only the
-- ones near the camera are worn, to spare phones. Where each hat sits: shared/ChristmasHatFits.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ChristmasHatFits = require(Shared:WaitForChild("ChristmasHatFits"))

local ChristmasHats = {}

local RANGE = 170 -- studs from the camera
local SLACK = 15 -- and this much further before one comes off again, so it doesn't flicker
local CHECK = 0.4 -- seconds between looks at who is near
local PER_CHECK = 25 -- new hats made at a time, so walking into a big zoo doesn't stutter

local RED, GREEN, WHITE = Color3.fromRGB(216, 50, 63), Color3.fromRGB(47, 143, 78), Color3.fromRGB(255, 248, 240)
local EDGE = 0.06 -- each block is this much bigger all round, so no two faces lie in one plane and flicker

-- Nikki is many parts welded to an unseen Root, so her hat goes on that: on top of her safari hat.
-- (Her Root is 5 x 5.6 x 4 studs before she's slimmed, with its underside at her feet.)
local NIKKI: ChristmasHatFits.Fit = { Size = Vector3.new(16, 17.92, 12.8), W = 9, D = 8, At = Vector3.new(0, 9.04, 0), Lean = -1 }

-- Words over a head, which have to go up to clear the hat: visitors' speech, Nikki's name and "!".
local LABELS: { [string]: boolean } = { Speech = true, KeeperLabel = true }

type Block = { Low: Vector3, High: Vector3, Color: Color3 }
type Hat = { Folder: Folder, Conns: { RBXScriptConnection }, Raised: { [BillboardGui]: Vector3 } }

local function half(x: number): number
	return math.floor(x * 2 + 0.5) / 2
end

-- The hat's blocks, in voxels from the middle of its underside: a white brim, three steps that
-- lean over to one side, and a pom-pom. The fits were checked with exactly these shapes.
function ChristmasHats.Blocks(fit: ChristmasHatFits.Fit): { Block }
	local w, d, lean = fit.W, fit.D, fit.Lean
	local k = (w + d) / 16
	local tall = if fit.Tall then 1.5 else 1
	local cloth = if fit.Green then GREEN else RED
	local blocks: { Block } = {}
	local function add(x: number, wide: number, deep: number, low: number, high: number, color: Color3)
		table.insert(blocks, { Low = Vector3.new(x - wide / 2, low, -deep / 2), High = Vector3.new(x + wide / 2, high, deep / 2), Color = color })
	end
	local y = math.max(1, half(2 * k))
	add(0, w, d, 0, y, WHITE)
	local tip, tipWide = 0, 0
	for _, s in {
		{ Wide = 6.5, Shift = 0, High = math.max(1, half(2.5 * k * tall)) },
		{ Wide = 4.5, Shift = 0.75, High = math.max(1, half(2 * k * tall)) },
		{ Wide = 3, Shift = 1.75, High = math.max(0.5, half(1.5 * k)) },
	} do
		tip, tipWide = lean * half(s.Shift * w / 8), math.max(1, half(s.Wide * w / 8))
		add(tip, tipWide, math.max(1, half(s.Wide * d / 8)), y, y + s.High, cloth)
		y += s.High
	end
	local pom = math.max(1, half(2.5 * k))
	if lean == 0 then
		add(0, pom, pom, y, y + pom, WHITE)
	else
		add(tip + lean * (tipWide + pom) / 2, pom, pom, y - pom, y, WHITE)
	end
	return blocks
end

function ChristmasHats.On(): boolean
	return Workspace:GetServerTimeNow() < Config.Christmas.Until
end

local function fitFor(inst: Instance): ChristmasHatFits.Fit?
	if inst.Name == "Root" and inst.Parent and inst.Parent.Name == "Zookeeper" then
		return NIKKI
	end
	return ChristmasHatFits[inst.Name]
end

-- How far the hat stands up above the wearer, in voxels.
local function rise(fit: ChristmasHatFits.Fit): number
	local top = 0
	for _, b in ChristmasHats.Blocks(fit) do
		top = math.max(top, fit.At.Y + b.High.Y)
	end
	return math.max(0, top - fit.Size.Y / 2)
end

local function putOn(host: BasePart, fit: ChristmasHatFits.Fit): Hat
	local folder = Instance.new("Folder")
	folder.Name = "ChristmasHat"
	local pieces: { { Part: Part, Weld: Weld, Middle: Vector3, Size: Vector3 } } = {}
	for _, b in ChristmasHats.Blocks(fit) do
		local part = Instance.new("Part")
		part.Name = "Hat"
		part.Color = b.Color
		part.Material = Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		local weld = Instance.new("Weld")
		weld.Part0 = host
		weld.Part1 = part
		weld.Parent = part
		part.Parent = folder
		table.insert(pieces, { Part = part, Weld = weld, Middle = fit.At + (b.Low + b.High) / 2, Size = b.High - b.Low + Vector3.one * EDGE * 2 })
	end
	-- The hat is whatever size its wearer is: visitors are slimmed, and animals bounce in.
	local function resize()
		local scale = host.Size / fit.Size
		for _, p in pieces do
			p.Part.Size = p.Size * scale
			p.Weld.C0 = CFrame.new(p.Middle * scale)
		end
	end
	-- An animal inside its den is see-through, so its hat has to be too.
	local function fade()
		for _, p in pieces do
			p.Part.Transparency = host.Transparency
		end
	end
	resize()
	folder.Parent = host -- goes with the animal when it leaves
	local conns = { host:GetPropertyChangedSignal("Size"):Connect(resize) }
	if fit ~= NIKKI then -- her Root is always see-through
		fade()
		table.insert(conns, host:GetPropertyChangedSignal("Transparency"):Connect(fade))
	end
	local raised: { [BillboardGui]: Vector3 } = {}
	local up = Vector3.new(0, rise(fit) * host.Size.Y / fit.Size.Y, 0)
	local function raise(inst: Instance)
		if inst:IsA("BillboardGui") and LABELS[inst.Name] and not raised[inst] then
			raised[inst] = up
			inst.StudsOffsetWorldSpace += up
		end
	end
	for _, child in host:GetChildren() do
		raise(child)
	end
	table.insert(conns, host.ChildAdded:Connect(raise))
	table.insert(conns, host.ChildRemoved:Connect(function(child)
		raised[child :: any] = nil
	end))
	return { Folder = folder, Conns = conns, Raised = raised }
end

local function takeOff(hat: Hat)
	for _, conn in hat.Conns do
		conn:Disconnect()
	end
	for gui, up in hat.Raised do
		gui.StudsOffsetWorldSpace -= up
	end
	hat.Folder:Destroy()
end

-- Dresses one animal that isn't in the zoo (the one leaping out of a crate). Returns how much
-- taller it is with its hat on, as a share of its own height; 0 when there's no hat.
function ChristmasHats.Wear(host: BasePart): number
	local fit = ChristmasHatFits[host.Name]
	if not fit or not ChristmasHats.On() then
		return 0
	end
	putOn(host, fit)
	return rise(fit) / fit.Size.Y
end

function ChristmasHats.Start()
	if not ChristmasHats.On() then
		return
	end
	local wearers: { [BasePart]: ChristmasHatFits.Fit } = {} -- everyone who could wear one
	local hats: { [BasePart]: Hat } = {}
	local conns: { RBXScriptConnection } = {}
	local over = false

	-- Animals are in Workspace.ZooAnimals > PlotNAnimals, visitors in Workspace.Visitors, Nikki
	-- is Workspace.Zookeeper and, in Studio, every animal there is in Workspace.AnimalShowcase.
	local function watch(name: string)
		local root = Workspace:WaitForChild(name)
		if over then
			return
		end
		local function add(inst: Instance)
			local fit = if inst:IsA("BasePart") then fitFor(inst) else nil
			if fit then
				wearers[inst :: BasePart] = fit
			end
		end
		local function remove(inst: Instance)
			if inst:IsA("BasePart") and wearers[inst] then
				wearers[inst] = nil
				local hat = hats[inst]
				if hat then
					hats[inst] = nil
					for _, conn in hat.Conns do
						conn:Disconnect()
					end
				end
			end
		end
		table.insert(conns, root.DescendantAdded:Connect(add))
		table.insert(conns, root.DescendantRemoving:Connect(remove))
		for _, inst in root:GetDescendants() do
			add(inst)
		end
	end
	task.spawn(watch, "ZooAnimals")
	task.spawn(watch, "Visitors")
	task.spawn(watch, "Zookeeper")
	if RunService:IsStudio() and Config.Dev.AnimalShowcase then
		task.spawn(watch, "AnimalShowcase")
	end

	task.spawn(function()
		while ChristmasHats.On() do
			local camera = Workspace.CurrentCamera
			-- During a crate opening the camera is far above the zoo: leave the hats as they are.
			if camera and not Workspace:GetAttribute("RevealStage") then
				local eye = camera.CFrame.Position
				local made = 0
				for host, fit in wearers do
					local hat = hats[host]
					local away = (host.Position - eye).Magnitude
					if hat and away > RANGE + SLACK then
						hats[host] = nil
						takeOff(hat)
					elseif not hat and away < RANGE and made < PER_CHECK then
						made += 1
						hats[host] = putOn(host, fit)
					end
				end
			end
			task.wait(CHECK)
		end
		over = true
		for _, conn in conns do
			conn:Disconnect()
		end
		for _, hat in hats do
			takeOff(hat)
		end
		table.clear(hats)
		table.clear(wearers)
	end)
end

return ChristmasHats
