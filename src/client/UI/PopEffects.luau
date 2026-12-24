--!strict
-- Bouncy "pop in" for new enclosure pieces and animals. The server tags each new part with
-- a PopAt time (and PopFromGround for pieces that should grow up out of the lawn); this
-- squashes it to nothing, then springs it up to full size with a little wobble.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Sounds = require(script.Parent:WaitForChild("Sounds"))

local PopEffects = {}

local DURATION = 0.85
local TOO_OLD = 1.5 -- seconds: parts that streamed in late just appear

local function elasticOut(t: number): number
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	return 2 ^ (-9 * t) * math.sin((t * 9 - 0.75) * (2 * math.pi / 3)) + 1
end

local function sparkle(at: Vector3)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(20, 1, 20)
	holder.CFrame = CFrame.new(at + Vector3.new(0, 1, 0))
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.6, 1.1)
	emitter.Speed = NumberRange.new(8, 16)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, -20, 0)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 140)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 180, 210)),
	})
	emitter.LightEmission = 0.6
	emitter.Parent = holder
	holder.Parent = Workspace
	emitter:Emit(40)
	task.delay(2, function()
		holder:Destroy()
	end)
end

local function pop(part: BasePart)
	local popAt = part:GetAttribute("PopAt")
	if type(popAt) ~= "number" or Workspace:GetServerTimeNow() - popAt > TOO_OLD then
		return
	end
	local fromGround = part:GetAttribute("PopFromGround") == true
	local fullSize = part.Size
	local baseCFrame = part.CFrame
	part.Size = fullSize * 0.01

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if part.Parent == nil then
			conn:Disconnect()
			return
		end
		local t = (Workspace:GetServerTimeNow() - popAt) / DURATION
		if t >= 1 then
			conn:Disconnect()
			part.Size = fullSize
			if fromGround then
				part.CFrame = baseCFrame
			end
			return
		end
		-- Height leads and width follows a moment later: a squash-and-stretch boing.
		local sy = math.max(0.01, elasticOut(t))
		local sxz = math.max(0.01, elasticOut(t - 0.07))
		part.Size = Vector3.new(fullSize.X * sxz, fullSize.Y * sy, fullSize.Z * sxz)
		if fromGround then
			-- Keep the bottom on the lawn while it grows.
			part.CFrame = baseCFrame * CFrame.new(0, -fullSize.Y * (1 - sy) / 2, 0)
		end
	end)
end

-- withSound: a soft pop sound too (animals moving into an enclosure, Cam 16 Dec).
local function watch(folder: Instance, withSound: boolean?)
	folder.DescendantAdded:Connect(function(inst)
		if inst:IsA("BasePart") then
			local popAt = inst:GetAttribute("PopAt")
			if withSound and type(popAt) == "number" and Workspace:GetServerTimeNow() - popAt < TOO_OLD then
				Sounds.Pop()
			end
			pop(inst)
		elseif inst:IsA("Model") then
			local popAt = inst:GetAttribute("PopAt")
			if type(popAt) == "number" and Workspace:GetServerTimeNow() - popAt < TOO_OLD then
				sparkle(inst:GetPivot().Position)
				-- An enclosure lands with a thump the moment it's there, new or moved, for its owner.
				local root = inst.Parent
				if root and root.Name == "ZooPlots" and root:GetAttribute("OwnerId") == Players.LocalPlayer.UserId then
					Sounds.Build("PlaceEnclosure")
				end
			end
		end
	end)
end

function PopEffects.Start()
	task.spawn(function()
		watch(Workspace:WaitForChild("ZooPlots"))
	end)
	task.spawn(function()
		watch(Workspace:WaitForChild("ZooAnimals"), true)
	end)
	-- Build mode: path tiles, buildings and decor boing in as they're placed.
	for _, name in { "Land", "Amenities", "ZooDecor" } do
		task.spawn(function()
			watch(Workspace:WaitForChild(name))
		end)
	end
end

return PopEffects
