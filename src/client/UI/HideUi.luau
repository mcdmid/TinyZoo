--!strict
-- "Hide UI" in Settings (Cam, 23 Dec): a clean screen for recording the zoo. It hides every
-- button, pill, menu, banner and prompt, the guide trail, the floating "do this" signs, Roblox's
-- own chat and player list, and the pictures of the phone's thumbstick and jump button (both
-- still work). What belongs to the zoo stays: "+5" coins, visitors chatting, wooden signs.
-- A small round eye stays in the top-right corner, where Settings was, and fades until it's
-- barely there. Tap it (or press H) to bring everything back.
-- The billboard photo (PhotoMode) hides the same things while you line up the shot, but has its
-- own buttons instead of the eye and keeps the thumbstick and jump button in view.
-- Nothing is saved: the UI is always back after rejoining or flying to another zoo.

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StoreVideo = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreVideo"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))

local HideUi = {}

local KEY = Enum.KeyCode.H
local HINT_SECONDS = 4 -- how long the eye and its hint show clearly
local FADED = 0.75 -- how see-through the eye is after that
local EDGE = 8

-- Screens that stay as they are.
local KEEP: { [string]: boolean } = {
	ShowUi = true, -- the eye
	TouchGui = true, -- the phone controls: only their pictures are hidden
	PreviewWarm = true, -- can't be seen; keeps the menu pictures loaded
	FlyingHome = true, -- covers the screen while flying
	Picture = true, -- Zoo Island's billboard pictures: part of the island, not buttons
	PhotoFinder = true, -- the billboard photo's viewfinder and buttons
	PhotoControls = true,
}
-- Filming the store video (Studio only, World/Film): the menus that are in a shot.
if StoreVideo.On() then
	for _, name in { "FilmSlate", "GachaMenu", "TravelMenu" } do
		KEEP[name] = true
	end
end
-- Floating labels in the world that tell the player what to do.
local WORLD_LABELS: { [string]: boolean } = { BuildHereSign = true, Sign = true, KeeperLabel = true }

local hidden = false
local conns: { RBXScriptConnection } = {}
local undo: { () -> () } = {}

-- Keeps a screen off, remembering whether it should be on afterwards: anything the game turns
-- on meanwhile (Nikki talking, a banner) waits until the UI is back.
local function coverScreen(gui: Instance)
	if not gui:IsA("LayerCollector") or KEEP[gui.Name] then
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

-- The server turns these labels on and off itself, so hide the words inside instead.
local function coverLabel(gui: Instance)
	if not gui:IsA("BillboardGui") or not WORLD_LABELS[gui.Name] then
		return
	end
	local function hide(child: Instance)
		if child:IsA("GuiObject") and child.Visible then
			child.Visible = false
			table.insert(undo, function()
				child.Visible = true
			end)
		end
	end
	for _, child in gui:GetChildren() do
		hide(child)
	end
	table.insert(conns, gui.ChildAdded:Connect(hide))
end

-- The thumbstick and jump button lose their pictures but still take touches.
local function coverControl(image: Instance)
	if not (image:IsA("ImageLabel") or image:IsA("ImageButton")) then
		return
	end
	local picture = image.Image
	image.Image = ""
	table.insert(conns, image:GetPropertyChangedSignal("Image"):Connect(function()
		if image.Image ~= "" then
			picture = image.Image
			image.Image = ""
		end
	end))
	table.insert(undo, function()
		image.Image = picture
	end)
end

local function coverControls(gui: Instance)
	if gui.Name ~= "TouchGui" then
		return
	end
	for _, d in gui:GetDescendants() do
		coverControl(d)
	end
	table.insert(conns, gui.DescendantAdded:Connect(coverControl))
end

local function coverRoblox()
	for _, item in Enum.CoreGuiType:GetEnumItems() do
		if item ~= Enum.CoreGuiType.All then
			pcall(function()
				if StarterGui:GetCoreGuiEnabled(item) then
					StarterGui:SetCoreGuiEnabled(item, false)
					table.insert(undo, function()
						StarterGui:SetCoreGuiEnabled(item, true)
					end)
				end
			end)
		end
	end
end

-- The eye that brings everything back.
local function showEye()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ShowUi"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 60

	local size = if Theme.IsTouch() then HudLayout.CornerButton else 48
	-- One group, so the button, its edge and the eye fade together.
	local group = Instance.new("CanvasGroup")
	group.Name = "Eye"
	group.BackgroundTransparency = 1
	group.AnchorPoint = Vector2.new(1, 0)
	group.Position = UDim2.new(1, -EDGE + 4, 0, EDGE - 4)
	group.Size = UDim2.fromOffset(size + 8, size + 8) -- room for the edge
	group.Parent = gui
	local button = Theme.Button(group, "", Theme.ButtonCream, UDim2.fromOffset(size, size), UDim2.fromOffset(4, 4))
	button.Name = "Show"
	Theme.Pad(button, 0)

	-- Drawn, because an eye symbol could come out blank on an iPad.
	local eye = Instance.new("Frame")
	eye.AnchorPoint = Vector2.new(0.5, 0.5)
	eye.Position = UDim2.fromScale(0.5, 0.47)
	eye.Size = UDim2.fromScale(0.62, 0.4)
	eye.BackgroundColor3 = Color3.new(1, 1, 1)
	eye.Parent = button
	Theme.Round(eye, 999)
	Theme.Stroke(eye, 3, Theme.Text)
	local pupil = Instance.new("Frame")
	pupil.AnchorPoint = Vector2.new(0.5, 0.5)
	pupil.Position = UDim2.fromScale(0.5, 0.5)
	pupil.Size = UDim2.fromScale(0.72, 0.72)
	pupil.SizeConstraint = Enum.SizeConstraint.RelativeYY
	pupil.BackgroundColor3 = Theme.Text
	pupil.Parent = eye
	Theme.Round(pupil, 999)

	local hint = Theme.Chip(gui, if Theme.ShowKeys() then "Click here or press H to show the UI" else "Tap here to show the UI", Theme.Panel, 15)
	hint.AnchorPoint = Vector2.new(1, 0.5)
	hint.Position = UDim2.new(1, -EDGE - size - 10, 0, EDGE + size / 2)

	button.Activated:Connect(HideUi.Show)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	table.insert(undo, function()
		gui:Destroy()
	end)
	task.delay(HINT_SECONDS, function()
		if gui.Parent then
			hint:Destroy()
			TweenService:Create(group, TweenInfo.new(0.8), { GroupTransparency = FADED }):Play()
		end
	end)
end

-- photo: hiding for the billboard photo. Returns whether the UI was hidden.
function HideUi.Hide(photo: boolean?): boolean
	-- Not in the middle of placing something: its buttons are the only way to finish.
	if hidden or Popup.Placing then
		return false
	end
	hidden = true
	local player = Players.LocalPlayer
	player:SetAttribute("UiHidden", true) -- this device only; the prompts and guide trail follow it
	Popup.UpdatePrompts()

	local playerGui = player:WaitForChild("PlayerGui")
	local function cover(gui: Instance)
		coverScreen(gui)
		if not photo then
			coverControls(gui)
		end
	end
	for _, gui in playerGui:GetChildren() do
		cover(gui)
	end
	table.insert(conns, playerGui.ChildAdded:Connect(cover))
	for _, d in Workspace:GetDescendants() do
		coverLabel(d)
	end
	table.insert(conns, Workspace.DescendantAdded:Connect(coverLabel))
	coverRoblox()
	if photo then
		return true
	end
	showEye()

	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == KEY then
			HideUi.Show()
		end
	end))
	return true
end

function HideUi.Show()
	if not hidden then
		return
	end
	hidden = false
	for _, conn in conns do
		conn:Disconnect()
	end
	table.clear(conns)
	local steps = undo
	undo = {}
	for _, step in steps do
		step()
	end
	Players.LocalPlayer:SetAttribute("UiHidden", nil)
	Popup.UpdatePrompts()
end

return HideUi
