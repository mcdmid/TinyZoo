--!strict
-- The view while building with touch: it lifts to look down over the zoo and the fingers move
-- it, like the building modes in tycoon games on phones. One finger on the ground slides the
-- view, two fingers slide, pinch and twist it. The thumbstick and jump button go away while
-- it's up, so the bottom corners are free for the build buttons; the character waits where it
-- was. With a mouse nothing here is used: the normal camera stays.
--
-- ZooPlacer and DecorPlacer say what a tap or a drag on their ghost does (Tools).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local TouchGestures = require(script.Parent:WaitForChild("TouchGestures"))

local BuildCamera = {}

export type Tools = {
	Pick: (pos: Vector2) -> string?, -- "Ghost" or "Paint" when a drag here is the tool's; nil = the view's
	Tap: (pos: Vector2) -> (),
	DragStart: (kind: string, pos: Vector2) -> (),
	DragMove: (kind: string, pos: Vector2) -> (),
	DragEnd: (kind: string) -> (),
	DragCancel: (kind: string) -> (),
}

export type Rect = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }

export type Session = {
	Ground: (pos: Vector2) -> Vector3?, -- the ground under a point on the screen
	Focus: () -> Vector3, -- the ground in the middle of the view
	Right: () -> Vector3, -- which way is right on the screen, along the ground
	Stop: () -> (),
}

local MIN_DISTANCE, MAX_DISTANCE = 24, 130
local EDGE = 56 -- dragging this close to the screen's edge slides the view along
local EDGE_SPEED = 0.9 -- view distances a second, right at the edge
local INTRO = 0.35

-- Steeper when high up (more of a plan), lower when close (you see what you're placing).
function BuildCamera.Pitch(distance: number): number
	local t = math.clamp((distance - MIN_DISTANCE) / (MAX_DISTANCE - MIN_DISTANCE), 0, 1)
	return math.rad(44 + 20 * t)
end

function BuildCamera.At(focus: Vector3, yaw: number, distance: number): CFrame
	return CFrame.new(focus) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(-BuildCamera.Pitch(distance), 0, 0) * CFrame.new(0, 0, distance)
end

-- Where a ray meets the ground (nil when it points at the sky).
function BuildCamera.Hit(ray: Ray, ground: number): Vector3?
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	return ray.Origin + ray.Direction * ((ground - ray.Origin.Y) / ray.Direction.Y)
end

-- True while a finger is near enough to a model on the screen to be grabbing it. Small things
-- get a thumb-sized area round them.
function BuildCamera.Touches(model: Model, pos: Vector2): boolean
	local camera = Workspace.CurrentCamera
	local cf, size = model:GetBoundingBox()
	local minX: number, minY: number = math.huge, math.huge
	local maxX: number, maxY: number = -math.huge, -math.huge
	for _, x in { -0.5, 0.5 } do
		for _, y in { -0.5, 0.5 } do
			for _, z in { -0.5, 0.5 } do
				local p = camera:WorldToViewportPoint((cf * CFrame.new(size.X * x, size.Y * y, size.Z * z)).Position)
				if p.Z <= 0 then
					return false
				end
				minX, maxX = math.min(minX, p.X) :: number, math.max(maxX, p.X) :: number
				minY, maxY = math.min(minY, p.Y) :: number, math.max(maxY, p.Y) :: number
			end
		end
	end
	local padX = math.max(12, (64 - (maxX - minX)) / 2)
	local padY = math.max(12, (64 - (maxY - minY)) / 2)
	return pos.X > minX - padX and pos.X < maxX + padX and pos.Y > minY - padY and pos.Y < maxY + padY
end

-- Where the view was when building last stopped, so opening the menu to pick another item (or
-- coming straight back) carries on from the same place.
local KEEP = 120 -- seconds
local lastView: { Focus: Vector3, Yaw: number, Distance: number, Root: Vector3, Clock: number }? = nil

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position else nil
end

function BuildCamera.Begin(at: Vector3, startDistance: number, bounds: Rect, tools: Tools): Session
	local player = Players.LocalPlayer
	local camera = Workspace.CurrentCamera
	local before = camera.CFrame
	local ground = at.Y
	local look = before.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local distance = startDistance
	local focus = at
	local intro = 0
	local last, here = lastView, rootPosition()
	if last and here and os.clock() - last.Clock < KEEP and (last.Root - here).Magnitude < 10
		and last.Focus.X >= bounds.MinX and last.Focus.X <= bounds.MaxX and last.Focus.Z >= bounds.MinZ and last.Focus.Z <= bounds.MaxZ then
		focus = Vector3.new(last.Focus.X, ground, last.Focus.Z)
		yaw = last.Yaw
		distance = math.max(last.Distance, startDistance * 0.7)
	end

	local function clampFocus(p: Vector3): Vector3
		return Vector3.new(math.clamp(p.X, bounds.MinX, bounds.MaxX), ground, math.clamp(p.Z, bounds.MinZ, bounds.MaxZ))
	end
	local function apply()
		camera.CFrame = BuildCamera.At(focus, yaw, distance)
	end
	local function groundAt(pos: Vector2): Vector3?
		local ray = camera:ViewportPointToRay(pos.X, pos.Y)
		return BuildCamera.Hit(ray, ground)
	end

	-- Keeps the ground under the fingers under the fingers.
	local function moveView(from: Vector2, to: Vector2, scale: number, twist: number)
		intro = INTRO
		apply()
		local was = groundAt(from)
		distance = math.clamp(distance / scale, MIN_DISTANCE, MAX_DISTANCE)
		yaw += twist
		apply()
		local now = groundAt(to)
		if was and now then
			local by = was - now
			-- Near the horizon a pixel is a very long way: never leap.
			local most = distance * 0.5
			if by.Magnitude > most then
				by = by.Unit * most
			end
			focus = clampFocus(focus + by)
			apply()
		end
	end

	local viewFrom = Vector2.zero
	local gestures = TouchGestures.New({
		Pick = function(pos)
			return tools.Pick(pos) or "View"
		end,
		Tap = tools.Tap,
		DragStart = function(kind, pos)
			if kind == "View" then
				viewFrom = pos
			else
				tools.DragStart(kind, pos)
			end
		end,
		DragMove = function(kind, pos)
			if kind == "View" then
				moveView(viewFrom, pos, 1, 0)
				viewFrom = pos
			else
				tools.DragMove(kind, pos)
			end
		end,
		DragEnd = function(kind)
			if kind ~= "View" then
				tools.DragEnd(kind)
			end
		end,
		DragCancel = function(kind)
			if kind ~= "View" then
				tools.DragCancel(kind)
			end
		end,
		View = moveView,
	})

	-- Touch positions leave out the top bar; the camera's screen points count it.
	local function screen(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y + GuiService:GetGuiInset().Y)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	GuiService.TouchControlsEnabled = false
	player:SetAttribute("TouchBuilding", true)

	local conns: { RBXScriptConnection } = {}
	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.Touch then
			gestures.Began(input, screen(input))
		end
	end))
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			gestures.Moved(input, screen(input))
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			gestures.Ended(input, screen(input))
		end
	end))
	table.insert(conns, UserInputService.WindowFocusReleased:Connect(gestures.Reset))
	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable -- e.g. the character respawned
			apply()
		end
		if intro < INTRO then
			intro = math.min(INTRO, intro + dt)
			local t = 1 - (1 - intro / INTRO) ^ 3
			camera.CFrame = before:Lerp(BuildCamera.At(focus, yaw, distance), t)
		end
		-- Holding something at the edge of the screen: slide the view that way.
		local kind, pos = gestures.Dragging()
		if kind and pos and kind ~= "View" then
			local view = camera.ViewportSize
			local function push(p: number, size: number): number
				if p < EDGE then
					return -(EDGE - math.max(p, 0)) / EDGE
				elseif p > size - EDGE then
					return (EDGE - math.max(size - p, 0)) / EDGE
				end
				return 0
			end
			local px, py = push(pos.X, view.X), push(pos.Y, view.Y)
			if px ~= 0 or py ~= 0 then
				local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
				local down = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
				focus = clampFocus(focus + (right * px + down * py) * distance * EDGE_SPEED * dt)
				apply()
				tools.DragMove(kind, pos)
			end
		end
	end))

	local stopped = false
	return {
		Ground = groundAt,
		Focus = function()
			return focus
		end,
		Right = function()
			return Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
		end,
		Stop = function()
			if stopped then
				return
			end
			stopped = true
			for _, c in conns do
				c:Disconnect()
			end
			camera.CameraType = Enum.CameraType.Custom
			-- Back behind the character, looking the way you'd turned the view.
			local root = rootPosition()
			if root then
				lastView = { Focus = focus, Yaw = yaw, Distance = distance, Root = root, Clock = os.clock() }
				local middle = root + Vector3.new(0, 1.5, 0)
				camera.CFrame = CFrame.new(middle) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 0, 16)
			end
			GuiService.TouchControlsEnabled = true
			player:SetAttribute("TouchBuilding", false)
		end,
	}
end

return BuildCamera
