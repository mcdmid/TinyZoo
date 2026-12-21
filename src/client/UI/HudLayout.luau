--!strict
-- Where the always-on buttons go. Each module still makes its own button; this places them.
--   Mouse: the row of four under the coin, rating and happiness pills, as before.
--   Touch (Cam's phone and iPad test, 21 Dec): the pills are in the top bar, the four menu
--   buttons are a small square in the top-left corner, and Build sits just above the jump
--   button. That keeps the bottom-left clear for the thumbstick and leaves the middle for the zoo.
-- Everything here hides while building with touch (the TouchBuilding attribute).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local HudLayout = {}

local GAP, EDGE = 10, 8

-- Side of the round menu buttons on touch.
local function menuSize(): number
	return if Theme.IsPhone() then 52 else 66
end

-- How far the square of menu buttons reaches in from the top-left corner.
function HudLayout.CornerSize(): number
	return EDGE + menuSize() * 2 + GAP
end

function HudLayout.Building(): boolean
	return Players.LocalPlayer:GetAttribute("TouchBuilding") == true
end

-- Calls fn now, and again when the screen, the input type or building mode changes.
function HudLayout.Watch(fn: () -> ())
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fn)
	Players.LocalPlayer:GetAttributeChangedSignal("TouchBuilding"):Connect(fn)
	Theme.OnInputChanged(fn)
end

function HudLayout.HideWhileBuilding(gui: ScreenGui)
	Players.LocalPlayer:GetAttributeChangedSignal("TouchBuilding"):Connect(function()
		gui.Enabled = not HudLayout.Building()
	end)
end

-- A menu button's place: slot 1 passport, 2 shop, 3 book, 4 gift.
function HudLayout.Dock(gui: ScreenGui, button: GuiButton, slot: number)
	HudLayout.HideWhileBuilding(gui)
	HudLayout.Watch(function()
		if Theme.IsTouch() then
			local size = menuSize()
			local column, row = (slot - 1) % 2, (slot - 1) // 2
			button.Size = UDim2.fromOffset(size, size)
			button.Position = UDim2.fromOffset(EDGE + column * (size + GAP), EDGE + row * (size + GAP))
		else
			button.Size = UDim2.fromOffset(60, 60)
			button.Position = UDim2.fromOffset(22 + (slot - 1) * 78, 212)
		end
	end)
end

-- Puts a button (anchored bottom middle) just above the phone's jump button. Roblox makes that
-- button when the character arrives and sizes it by the screen, so read where it really is.
function HudLayout.AboveJump(gui: ScreenGui, button: GuiButton)
	local view = gui.AbsoluteSize
	local small = math.min(Workspace.CurrentCamera.ViewportSize.X, Workspace.CurrentCamera.ViewportSize.Y) <= 500
	local size = if small then 70 else 120
	-- Roblox's own placing, for before the button exists.
	local x, y = view.X - (size * 1.5 - 10) + size / 2, view.Y - size - 20
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 0 then
		local at = jump.AbsolutePosition - gui.AbsolutePosition
		x, y = at.X + jump.AbsoluteSize.X / 2, at.Y
	end
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.fromOffset(x, y - 14)
end

return HudLayout
