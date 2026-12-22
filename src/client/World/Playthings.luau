--!strict
-- Decor that moves when somebody is on it (Cam, 21 Dec: "anything the player or visitors would
-- be expected to interact with, they should be able to do it"): swings swing, the see-saw tips
-- and the bunny rocks. Also the ride down the slide, and the telescope's view.
--
-- The server (Benches) only says who is sitting where. Each client moves the parts itself, so
-- it's smooth: a seated player is welded to the seat and goes along, and a visitor (the seat's
-- "Sitter") is carried by hand.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SmoothMoves = require(script.Parent:WaitForChild("SmoothMoves"))

local Playthings = {}

local TAG = "Plaything"
-- How far (degrees) and how long one there-and-back takes (seconds).
local MOTION: { [string]: { Deg: number, Period: number } } = {
	Swing = { Deg = 20, Period = 2.6 },
	Seesaw = { Deg = 11, Period = 2.4 },
	Rock = { Deg = 12, Period = 1.1 },
}
local SLIDE_SPEED = 17 -- studs a second down the chute
local LOOK_FOV = 18

type Thing = { Model: Model, Rest: { [BasePart]: CFrame }, Blend: number, Phase: number }
local things: { [Model]: Thing } = {}

local function sitterOf(seat: Instance): ObjectValue?
	local sitter = seat:FindFirstChild("Sitter")
	return if sitter and sitter:IsA("ObjectValue") then sitter else nil
end

local function ridden(model: Model): boolean
	for _, seat in model:GetChildren() do
		if seat:IsA("Seat") and seat:GetAttribute("Moves") and (seat.Occupant or sitterOf(seat)) then
			return true
		end
	end
	return false
end

local function step(thing: Thing, dt: number)
	local model = thing.Model
	local motion = MOTION[tostring(model:GetAttribute("MoveKind"))]
	local pivot = model:GetAttribute("MovePivot")
	if not motion or typeof(pivot) ~= "CFrame" then
		return
	end
	local on = ridden(model)
	if not on and thing.Blend <= 0 then
		return
	end
	thing.Blend = math.clamp(thing.Blend + (if on then dt else -dt) / 1.2, 0, 1)
	thing.Phase = if thing.Blend > 0 then thing.Phase + dt * 2 * math.pi / motion.Period else 0
	local angle = math.rad(motion.Deg) * math.sin(thing.Phase) * thing.Blend
	local turn = if model:GetAttribute("MoveAxis") == "X" then CFrame.Angles(angle, 0, 0) else CFrame.Angles(0, 0, angle)
	local change = pivot * turn * pivot:Inverse()
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Moves") then
			local rest = thing.Rest[child]
			if not rest then
				rest = child.CFrame
				thing.Rest[child] = rest
			end
			child.CFrame = change * rest
			local sitter = sitterOf(child)
			local part = if sitter then sitter.Value else nil
			local sits = if sitter then sitter:GetAttribute("Rest") else nil
			if part and part:IsA("BasePart") and typeof(sits) == "CFrame" then
				SmoothMoves.Hold(part)
				part.CFrame = change * sits
			end
		end
	end
end

-- The slide: up the ladder, sit down and follow the chute. The character is the player's own,
-- so moving it here shows for everyone.
local sliding = false
local function slide(prompt: ProximityPrompt)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local model = prompt:FindFirstAncestorOfClass("Model")
	if sliding or not (humanoid and root and root:IsA("BasePart") and model) or humanoid.Health <= 0 or humanoid.Sit then
		return
	end
	local path: { Vector3 } = {}
	while true do
		local p = model:GetAttribute("Slide" .. (#path + 1))
		if typeof(p) ~= "Vector3" then
			break
		end
		table.insert(path, p)
	end
	if #path < 3 then
		return
	end
	sliding = true
	-- The slide's own box would push the rider about, so it lets this player through meanwhile.
	local solid: { BasePart } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			part.CanCollide = false
			table.insert(solid, part)
		end
	end
	local lift = Vector3.new(0, root.Size.Y / 2 + 0.6, 0)
	local down = path[#path] - path[2]
	local face = Vector3.new(down.X, 0, down.Z).Unit
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local climbing = i == 1
		local time = (b - a).Magnitude / (if climbing then 12 else SLIDE_SPEED)
		local t = 0
		while t < time and root.Parent and humanoid.Health > 0 do
			t += RunService.PreSimulation:Wait()
			if not climbing then
				humanoid.Sit = true
			end
			local at = a:Lerp(b, math.min(1, t / time)) + lift
			root.CFrame = CFrame.lookAt(at, at + face)
			root.AssemblyLinearVelocity = if climbing then Vector3.zero else (b - a).Unit * SLIDE_SPEED
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
	if root.Parent then
		root.AssemblyLinearVelocity = face * 6
		humanoid.Sit = false
	end
	for _, part in solid do
		part.CanCollide = true
	end
	sliding = false
end

-- Telescope and coin viewer: the view out of its far end, zoomed in, until the player walks off
-- (or taps Look again). Moving the mouse (or a finger) about turns it. The camera is ours
-- meanwhile: going through first person instead left the mouse locked afterwards.
local LOOK_YAW, LOOK_PITCH = math.rad(65), math.rad(20) -- how far it turns each way
local looking = false
local function look(prompt: ProximityPrompt)
	if looking then
		looking = false
		return
	end
	local camera = Workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local model = prompt:FindFirstAncestorOfClass("Model")
	local eye = prompt.Parent
	if not (camera and humanoid and root and root:IsA("BasePart") and model and eye and eye:IsA("Attachment")) or humanoid.Sit then
		return
	end
	local out = model:GetPivot().Position - eye.WorldPosition
	out = Vector3.new(out.X, 0, out.Z)
	if out.Magnitude < 0.1 then
		return
	end
	looking = true
	local start = root.Position
	local rest = CFrame.lookAlong(eye.WorldPosition + out.Unit * 1.5 + Vector3.new(0, 1, 0), out.Unit)
	local hidden: { BasePart } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 1
			table.insert(hidden, part)
		end
	end
	local before = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = rest
	TweenService:Create(camera, TweenInfo.new(0.5), { FieldOfView = LOOK_FOV }):Play()
	local yaw, pitch = 0, 0
	-- Ends if they walk, are moved somewhere else, or the telescope is taken away.
	while looking and humanoid.Parent and humanoid.Health > 0 and model.Parent
		and humanoid.MoveDirection.Magnitude < 0.1 and (root.Position - start).Magnitude < 3 do
		local dt = RunService.RenderStepped:Wait()
		local at, view = UserInputService:GetMouseLocation(), camera.ViewportSize
		local ease = math.min(1, dt * 4)
		yaw += (-math.clamp(at.X / view.X * 2 - 1, -1, 1) * LOOK_YAW - yaw) * ease
		pitch += (-math.clamp(at.Y / view.Y * 2 - 1, -1, 1) * LOOK_PITCH - pitch) * ease
		camera.CFrame = rest * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	end
	looking = false
	for _, part in hidden do
		part.LocalTransparencyModifier = 0
	end
	camera.CameraType = Enum.CameraType.Custom
	TweenService:Create(camera, TweenInfo.new(0.4), { FieldOfView = before }):Play()
end

function Playthings.Start()
	local function add(model: Instance)
		if model:IsA("Model") then
			things[model] = { Model = model, Rest = {}, Blend = 0, Phase = 0 }
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
		things[model :: Model] = nil
	end)
	for _, model in CollectionService:GetTagged(TAG) do
		add(model)
	end
	RunService.PreSimulation:Connect(function(dt)
		for _, thing in things do
			step(thing, dt)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "Slide" then
			slide(prompt)
		elseif prompt.Name == "Look" then
			look(prompt)
		end
	end)
end

return Playthings
