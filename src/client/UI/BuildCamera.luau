--!strict
-- Build mode's camera: a 3/4 bird's-eye view that swoops over the enclosure being decorated
-- and snaps to it, so building is clearly its own mode. The character stops while it's on.
-- Turn the view a quarter at a time (BuildCamera.Turn), zoom with the mouse wheel or a pinch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))

local BuildCamera = {}

local active = false
local plotNow: number? = nil
local yaw = 0 -- radians round the enclosure
local distance = Config.BuildCamera.Distance
local conns: { RBXScriptConnection } = {}
local exitToken = 0
local savedType: Enum.CameraType? = nil

local function controls(): any?
	local player = Players.LocalPlayer
	local scripts = player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if not module then
		return nil
	end
	local ok, playerModule = pcall(require, module :: ModuleScript)
	return if ok then (playerModule :: any):GetControls() else nil
end

local function goal(): CFrame
	local centre = ZooPlots.Centres[plotNow :: number] + Vector3.new(0, 2, 0)
	local pitch = math.rad(Config.BuildCamera.Pitch)
	local flat = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	local eye = centre + flat * math.cos(pitch) * distance + Vector3.new(0, math.sin(pitch) * distance, 0)
	return CFrame.lookAt(eye, centre)
end

function BuildCamera.IsActive(): boolean
	return active
end

-- Swoops to a 3/4 view of the plot (from the visitors' path side, a little round the corner).
function BuildCamera.Enter(plot: number)
	exitToken += 1
	local camera = Workspace.CurrentCamera
	if active and plotNow == plot then
		return
	end
	if not active then
		savedType = camera.CameraType
		local c = controls()
		if c then
			c:Disable()
		end
	end
	local out = ZooAreas.PathDirection(ZooPlots.Turns[plot])
	yaw = math.atan2(out.X, out.Z) + math.rad(35)
	plotNow = plot
	active = true
	camera.CameraType = Enum.CameraType.Scriptable
	for _, c in conns do
		c:Disconnect()
	end
	conns = {}
	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		local cam = Workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = cam.CFrame:Lerp(goal(), 1 - math.exp(-dt * 7))
	end))
	table.insert(conns, UserInputService.InputChanged:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
			BuildCamera.Zoom(-input.Position.Z * 4)
		end
	end))
	local lastScale = 1
	table.insert(conns, UserInputService.TouchPinch:Connect(function(_touches, scale, _velocity, state, processed)
		if processed then
			return
		end
		if state == Enum.UserInputState.Begin then
			lastScale = 1
		end
		BuildCamera.Zoom((lastScale - scale) * 40)
		lastScale = scale
	end))
end

-- Turns the view round the enclosure by a quarter (dir = 1 or -1).
function BuildCamera.Turn(dir: number)
	yaw += dir * math.pi / 2
end

function BuildCamera.Zoom(by: number)
	distance = math.clamp(distance + by, Config.BuildCamera.MinDistance, Config.BuildCamera.MaxDistance)
end

function BuildCamera.Exit()
	exitToken += 1
	if not active then
		return
	end
	active = false
	plotNow = nil
	for _, c in conns do
		c:Disconnect()
	end
	conns = {}
	local camera = Workspace.CurrentCamera
	camera.CameraType = savedType or Enum.CameraType.Custom
	if camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
	local c = controls()
	if c then
		c:Enable()
	end
end

-- Leaves build mode in a moment, unless something enters it again first (menus hand over to
-- the placer and back without the camera bouncing out).
function BuildCamera.ExitSoon()
	exitToken += 1
	local token = exitToken
	task.delay(0.45, function()
		if token == exitToken then
			BuildCamera.Exit()
		end
	end)
end

return BuildCamera
