--!strict
-- The 📷 billboard photo: a viewfinder in the billboard's shape while the owner lines up their
-- zoo. Snap saves the camera's place and direction as the zoo's billboard picture.
-- Everything else on the screen hides (HideUi), except the phone's thumbstick and jump button,
-- so you can walk about to find the shot (Cam, 24 Dec: "I can't move when I'm in camera mode").
-- "First person" looks through the keeper's own eyes; "Step back" returns to the usual camera.
-- On touch the buttons run down the right edge, above the jump button, like a phone's camera.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local HideUi = require(script.Parent:WaitForChild("HideUi"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))

local PhotoMode = {}

local BILLBOARD_FOV = 50 -- the camera on Zoo Island's billboards (World/Billboards)
local BILLBOARD_ASPECT = 1.6 -- 16 x 10
local USUAL_DISTANCE = 12.5 -- Roblox's own starting distance from the character
local HINT_SECONDS = 6
local EDGE, GAP = 8, 10

type FirstPerson = { Toggle: () -> boolean, Leave: () -> () }

-- Switches Roblox's own camera in and out of first person, so looking round and walking work
-- just as they do in any game.
local function firstPersonSwitch(): FirstPerson
	local player = Players.LocalPlayer
	local nearest = player.CameraMinZoomDistance
	local on = false
	local distance = USUAL_DISTANCE

	local function leave()
		if not on then
			return
		end
		on = false
		-- Roblox stays zoomed right in after first person. Raising the nearest distance for a
		-- moment pushes the camera back to where it was.
		player.CameraMinZoomDistance = math.clamp(distance, nearest, math.max(nearest, player.CameraMaxZoomDistance))
		player.CameraMode = Enum.CameraMode.Classic
		task.delay(0.15, function()
			player.CameraMinZoomDistance = nearest
			if not on then
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end
		end)
	end

	local function toggle(): boolean
		if on then
			leave()
		else
			local camera = Workspace.CurrentCamera
			local away = (camera.CFrame.Position - camera.Focus.Position).Magnitude
			distance = if away > 2 then away else USUAL_DISTANCE
			on = true
			player.CameraMode = Enum.CameraMode.LockFirstPerson
		end
		return on
	end

	return { Toggle = toggle, Leave = leave }
end

local function screen(name: string, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = 30
	return gui
end

-- onSnap saves the picture (it may take a moment) and returns what to tell the player.
function PhotoMode.Open(onSnap: (CFrame) -> string)
	if not HideUi.Hide(true) then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local touch = Theme.IsTouch()
	local finder = screen("PhotoFinder", Enum.ScreenInsets.None) -- the whole screen, like the camera
	local controls = screen("PhotoControls", Enum.ScreenInsets.CoreUISafeInsets)

	-- The viewfinder shows exactly what the billboard will: its camera sees a bit less than the
	-- player's, so the frame is that much smaller than the screen.
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local tall = math.tan(math.rad(BILLBOARD_FOV / 2)) / math.tan(math.rad(Workspace.CurrentCamera.FieldOfView / 2))
	frame.Size = UDim2.fromScale(tall * BILLBOARD_ASPECT, tall)
	frame.BackgroundTransparency = 1
	frame.Parent = finder
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = if touch then 3 else 4
	stroke.Transparency = 0.2
	stroke.Parent = frame
	Theme.Round(frame, 24)

	local hint = Theme.Chip(finder, "Walk and look around to frame your zoo, then Snap!", Theme.Sun, if touch then 14 else 18)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0, if touch then 8 else 24)
	task.delay(HINT_SECONDS, function()
		hint:Destroy()
	end)

	local LOOK_IN, LOOK_BACK = "👀 First person", "👀 Step back"
	local cancel: TextButton, view: TextButton, snap: TextButton
	if touch then
		local small, big = HudLayout.CornerButton, if Theme.IsPhone() then 60 else 72
		cancel = Theme.Button(controls, "", Theme.Peach, UDim2.fromOffset(small, small), UDim2.new(1, -EDGE, 0, EDGE))
		Theme.Pad(cancel, 0, 0, 3, 0)
		Theme.Cross(cancel, 20, Color3.new(1, 1, 1))
		view = Theme.Button(controls, LOOK_IN, Theme.ButtonCream, UDim2.fromOffset(128, 38), UDim2.new(1, -EDGE, 0, EDGE + small + GAP))
		Theme.Pad(view, 6, 10, 9, 10)
		snap = Theme.IconButton(controls, "📷", nil, Theme.Leaf, big, UDim2.new(1, -EDGE, 0, EDGE + small + GAP + 38 + GAP))
		for _, button in { cancel, view, snap } do
			button.AnchorPoint = Vector2.new(1, 0)
		end
	else
		view = Theme.Button(controls, LOOK_IN, Theme.ButtonCream, UDim2.fromOffset(200, 64), UDim2.new(0.5, -310, 1, -84))
		snap = Theme.Button(controls, "📷 Snap", Theme.Leaf, UDim2.fromOffset(200, 64), UDim2.new(0.5, -100, 1, -84))
		cancel = Theme.Button(controls, "Cancel", Theme.ButtonCream, UDim2.fromOffset(200, 64), UDim2.new(0.5, 110, 1, -84))
	end
	cancel.Name, view.Name, snap.Name = "Cancel", "View", "Snap"
	-- First person locks the mouse to the middle of the screen; a Modal button keeps it free to
	-- click these (hold the right mouse button to look round).
	snap.Modal = true
	finder.Parent = playerGui
	controls.Parent = playerGui

	local firstPerson = firstPersonSwitch()
	local closed, snapping = false, false
	local function close()
		if closed then
			return
		end
		closed = true
		firstPerson.Leave()
		finder:Destroy()
		controls:Destroy()
		HideUi.Show()
	end
	cancel.Activated:Connect(function()
		if not snapping then
			close()
		end
	end)
	view.Activated:Connect(function()
		if not snapping then
			view.Text = if firstPerson.Toggle() then LOOK_BACK else LOOK_IN
		end
	end)
	snap.Activated:Connect(function()
		if snapping then
			return
		end
		snapping = true
		local shot = Workspace.CurrentCamera.CFrame
		-- A quick white flash, like a camera.
		local flash = Instance.new("Frame")
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = Color3.new(1, 1, 1)
		flash.Parent = finder
		local t0 = os.clock()
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			local k = (os.clock() - t0) / 0.35
			flash.BackgroundTransparency = math.min(1, k)
			if k >= 1 then
				conn:Disconnect()
			end
		end)
		local message = onSnap(shot)
		task.wait(0.4)
		close()
		Popup.Toast(message)
	end)
end

return PhotoMode
