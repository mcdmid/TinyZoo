--!strict
-- A soft, sparkly trail of little diamonds along the path from the player to their current
-- objective (the server sets the "ObjectiveTarget" attribute). It follows the walkable path
-- using Roblox pathfinding, falls back to a straight line, and hides when there's no
-- objective, the player has arrived or the UI is hidden (HideUi). Only this player sees it.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Guidance = {}

local SPACING = 3 -- studs between diamonds
local START_GAP = 3 -- leave this much room in front of the player
local ARRIVED = 7 -- hide the trail this close to the target
local MAX_DOTS = 90
local REPATH_MOVE = 3 -- recompute after the player has moved this far
local COLOR = Color3.fromRGB(255, 236, 150)

function Guidance.Start()
	local player = Players.LocalPlayer
	local folder = Instance.new("Folder")
	folder.Name = "GuidanceTrail"
	folder.Parent = Workspace

	local dots: { BasePart } = {}
	local points: { Vector3 } = {} -- where each visible diamond sits
	local path = PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 5,
		AgentCanJump = false,
		WaypointSpacing = 4,
	})

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude

	local function dot(i: number): BasePart
		local d = dots[i]
		if not d then
			local part = Instance.new("Part")
			part.Name = "Dot"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.Neon
			part.Color = COLOR
			part.Size = Vector3.new(0.8, 0.12, 0.8)
			part.Parent = folder
			dots[i] = part
			d = part
		end
		return d
	end

	-- The ground under a point (so the diamonds sit on tiles, steps and slopes).
	local function ground(p: Vector3): Vector3
		local filter: { Instance } = { folder }
		if player.Character then
			table.insert(filter, player.Character)
		end
		local visitors = Workspace:FindFirstChild("Visitors")
		if visitors then
			table.insert(filter, visitors)
		end
		rayParams.FilterDescendantsInstances = filter
		local hit = Workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), rayParams)
		return if hit then hit.Position else p
	end

	-- Lays diamonds every SPACING studs along a polyline.
	local function layOut(line: { Vector3 })
		local result = {}
		local carry = START_GAP
		for i = 1, #line - 1 do
			local a, b = line[i], line[i + 1]
			local len = (b - a).Magnitude
			local along = carry
			while along < len and #result < MAX_DOTS do
				table.insert(result, ground(a:Lerp(b, along / len)))
				along += SPACING
			end
			carry = along - len
		end
		-- Don't put diamonds right on top of the target.
		local target = line[#line]
		while #result > 0 and (result[#result] - target).Magnitude < 2.5 do
			table.remove(result)
		end
		points = result
		for i = #result + 1, #dots do
			dots[i].Transparency = 1
		end
	end

	local lastFrom: Vector3? = nil
	local lastTarget: Vector3? = nil

	local function refresh()
		local target = player:GetAttribute("ObjectiveTarget")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if typeof(target) ~= "Vector3" or not root or player:GetAttribute("UiHidden") == true then
			layOut({})
			lastTarget = nil
			return
		end
		local feet = root.Position - Vector3.new(0, 3, 0)
		local flat = Vector3.new(target.X - feet.X, 0, target.Z - feet.Z)
		if flat.Magnitude < ARRIVED then
			layOut({})
			lastTarget = nil
			return
		end
		if lastTarget == target and lastFrom and (feet - lastFrom).Magnitude < REPATH_MOVE then
			return
		end
		lastFrom, lastTarget = feet, target

		local line: { Vector3 } = {}
		local ok = pcall(function()
			path:ComputeAsync(feet, target)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			for _, waypoint in path:GetWaypoints() do
				table.insert(line, waypoint.Position)
			end
		end
		if #line < 2 then
			line = { feet, target }
		end
		layOut(line)
	end

	task.spawn(function()
		while true do
			refresh()
			task.wait(0.4)
		end
	end)
	player:GetAttributeChangedSignal("ObjectiveTarget"):Connect(function()
		lastTarget = nil
	end)

	-- A gentle shimmer that flows along the trail towards the objective.
	-- 30 times a second is plenty for it, and half the work on a phone (up to 90 diamonds).
	local drawn = 0
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		if t - drawn < 0.03 then
			return
		end
		drawn = t
		for i, p in points do
			local wave = (math.sin(t * 4 - i * 0.55) + 1) / 2 -- 0..1
			local d = dot(i)
			local s = 0.6 + wave * 0.35
			d.Size = Vector3.new(s, 0.12, s)
			d.Transparency = 0.55 - wave * 0.4
			d.CFrame = CFrame.new(p + Vector3.new(0, 0.12 + wave * 0.15, 0)) * CFrame.Angles(0, math.rad(45 + t * 40 % 360), 0)
		end
	end)
end

return Guidance
