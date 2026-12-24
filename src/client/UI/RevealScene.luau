--!strict
-- The little stage where a won crate opens (GachaReveal), out in the real 3D world.
--
-- Roblox redraws a ViewportFrame's picture only now and then when the graphics are turned down,
-- as they are on most phones, however smoothly the game itself is running (Cam, 24 Dec: the
-- crate and the animal's turn looked choppy on a phone). The real world is drawn every frame. So
-- the camera hops to a stage high above the zoo, with nothing else in sight, and hops back
-- afterwards. That also saves the phone from drawing the zoo meanwhile.
--
-- Anything that belongs behind the crate goes on a big screen at the back (Back). Menus on this
-- device are switched off while the stage shows, because they'd cover it.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local World = script.Parent.Parent:WaitForChild("World")
local DayNight = require(World:WaitForChild("DayNight"))

local RevealScene = {}

local HEIGHT = 4000 -- studs above the zoo
local BACK = 60 -- studs from the camera to the screen at the back
local SCREEN_W, SCREEN_H = 4200, 2400 -- its size, in design pixels: past the edges of any monitor
local KEEP: { [string]: boolean } = { PreviewWarm = true } -- can't be seen; keeps menu pictures loaded

export type Scene = {
	Origin: CFrame, -- the middle of the stage: place things relative to this
	Folder: Folder, -- put 3D things in here
	Back: Frame, -- the screen at the back
	-- Shows the stage. gui is the reveal's own screen and stage its frame in it.
	Show: (self: Scene, gui: ScreenGui, stage: GuiObject) -> (),
	-- Sizes the picture so one design pixel is `scale` real ones, with its middle at `centre`.
	-- centre counts from the corner of a ScreenGui that ignores the top bar, not from below the bar.
	Fit: (self: Scene, scale: number, centre: Vector2) -> (),
	-- Points the camera: from and at are relative to the middle of the stage, shift is in design pixels.
	Look: (self: Scene, from: Vector3, at: Vector3, shift: Vector2) -> (),
	-- Back to the zoo, exactly as it was. Safe to call twice.
	Hide: (self: Scene) -> (),
	Destroy: (self: Scene) -> (),
}

-- viewHeight design pixels cover viewAngle degrees, whatever the screen's shape.
function RevealScene.New(viewHeight: number, viewAngle: number, backdrop: Color3): Scene
	local eye = Workspace.CurrentCamera.CFrame.Position
	local slope = math.tan(math.rad(viewAngle / 2)) / (viewHeight / 2) -- studs across a design pixel, one stud away
	local studs = slope * BACK -- and at the screen at the back

	local folder = Instance.new("Folder")
	folder.Name = "RevealScene"
	local screen = Instance.new("Part")
	screen.Name = "Back"
	screen.Anchored = true
	screen.CanCollide = false
	screen.CanQuery = false
	screen.CanTouch = false
	screen.CastShadow = false
	screen.Transparency = 1
	screen.Size = Vector3.new(SCREEN_W * studs, SCREEN_H * studs, 0.2)
	screen.CFrame = CFrame.new(eye.X, HEIGHT, eye.Z + BACK)
	screen.Parent = folder
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(SCREEN_W, SCREEN_H)
	surface.LightInfluence = 0
	surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	surface.Parent = screen
	local back = Instance.new("Frame")
	back.Name = "Backdrop"
	back.BorderSizePixel = 0
	back.BackgroundColor3 = backdrop
	back.Size = UDim2.fromScale(1, 1)
	back.Parent = surface
	folder.Parent = Workspace

	local scene = {} :: Scene
	scene.Origin = CFrame.new(eye.X, HEIGHT, eye.Z)
	scene.Folder = folder
	scene.Back = back

	local showing = false
	local undo: { () -> () } = {}
	local conns: { RBXScriptConnection } = {}
	local offset = Vector2.zero -- from the middle of the screen to the middle of the picture

	-- Off until the stage goes. Whatever the game turns on meanwhile waits until then.
	local function cover(gui: Instance, below: number)
		if not gui:IsA("ScreenGui") or KEEP[gui.Name] or gui.DisplayOrder > below then
			return
		end
		local wanted = gui.Enabled
		gui.Enabled = false
		table.insert(conns, gui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if gui.Enabled then
				wanted = true
				gui.Enabled = false
			end
		end))
		table.insert(undo, function()
			if wanted and gui.Parent then
				gui.Enabled = true
			end
		end)
	end

	function scene.Show(_self: Scene, own: ScreenGui, stage: GuiObject)
		if showing then
			return
		end
		showing = true
		for _, child in own:GetChildren() do
			if child:IsA("GuiObject") and child ~= stage and child.Visible then
				child.Visible = false
				table.insert(undo, function()
					child.Visible = true
				end)
			end
		end
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		for _, gui in playerGui:GetChildren() do
			if gui ~= own then
				cover(gui, own.DisplayOrder)
			end
		end
		table.insert(conns, playerGui.ChildAdded:Connect(function(gui)
			cover(gui, own.DisplayOrder)
		end))

		local camera = Workspace.CurrentCamera
		local was, wasType, wasView = camera.CFrame, camera.CameraType, camera.FieldOfView
		camera.CameraType = Enum.CameraType.Scriptable
		table.insert(undo, function()
			camera.FieldOfView = wasView
			camera.CFrame = was -- before the type: the player's camera carries on from here
			camera.CameraType = wasType
		end)

		-- The same soft daylight whatever the time in the zoo, coming over the viewer's shoulder.
		DayNight.Studio(true)
		Workspace:SetAttribute("RevealStage", true) -- this device only; see World/Detail
		table.insert(undo, function()
			Workspace:SetAttribute("RevealStage", nil)
			DayNight.Studio(false)
		end)
		local sun = Lighting:GetSunDirection()
		local turn = math.atan2(sun.X, sun.Z) - math.atan2(0.6, -0.8)
		scene.Origin = CFrame.new(eye.X, HEIGHT, eye.Z) * CFrame.Angles(0, turn, 0)
	end

	function scene.Fit(_self: Scene, scale: number, centre: Vector2)
		if not showing then
			return
		end
		local camera = Workspace.CurrentCamera
		local half = slope * camera.ViewportSize.Y / 2 / scale -- tan of half the view's height
		camera.FieldOfView = math.deg(math.atan(half)) * 2
		-- Notches and rounded corners can make the 3D picture bigger than the part menus may use,
		-- so measure where things really land and correct for it.
		local cf = camera.CFrame
		local a = camera:WorldToViewportPoint(cf * Vector3.new(0, 0, -BACK))
		local b = camera:WorldToViewportPoint(cf * Vector3.new(0, 1, -BACK))
		local got = math.abs(a.Y - b.Y) -- real pixels a stud, at the screen at the back
		if got > 0.01 then
			camera.FieldOfView = math.clamp(math.deg(math.atan(half * got * studs / scale)) * 2, 5, 110)
		end
		offset = (centre - Vector2.new(a.X, a.Y)) / scale
	end

	function scene.Look(_self: Scene, from: Vector3, at: Vector3, shift: Vector2)
		if not showing then
			return
		end
		local camera = Workspace.CurrentCamera
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable -- respawning gives the camera back to the player
		end
		local by = (offset + shift) * slope
		local view = CFrame.lookAt(scene.Origin * from, scene.Origin * at)
		-- Turning the camera a touch slides the whole picture along.
		camera.CFrame = view * CFrame.Angles(math.atan(by.Y), math.atan(by.X), 0)
		screen.CFrame = view * CFrame.new(0, 0, -BACK) * CFrame.Angles(0, math.pi, 0)
	end

	function scene.Hide(_self: Scene)
		if not showing then
			return
		end
		showing = false
		for _, conn in conns do
			conn:Disconnect()
		end
		table.clear(conns)
		for _, step in undo do
			step()
		end
		table.clear(undo)
	end

	function scene.Destroy(self: Scene)
		self:Hide()
		folder:Destroy()
	end
	return scene
end

return RevealScene
