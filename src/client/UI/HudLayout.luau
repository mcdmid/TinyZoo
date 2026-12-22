--!strict
-- Where the always-on buttons go. Each module still makes its own button; this places them.
--   Mouse: the row of four under the coin, rating and happiness pills, as before.
--   Touch (Cam's phone and iPad test, 21 Dec): the pills are in the top bar, the four menu
--   buttons are a small square in the top-left corner, and Build sits under Settings in the
--   top right. That keeps the bottom-left clear for the thumbstick and leaves the middle for the zoo.
-- Cam, 22 Dec: the round buttons 10% smaller (52, 66 and 46 before), the pills 15% smaller.
-- Everything here hides while building with touch (the TouchBuilding attribute).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent:WaitForChild("Theme"))

local HudLayout = {}

local GAP, EDGE = 10, 8

-- Settings and Build, one above the other in the top-right corner on touch.
HudLayout.CornerButton = 41

-- Side of the round menu buttons on touch.
local function menuSize(): number
	return if Theme.IsPhone() then 47 else 59
end

-- How wide that square is.
function HudLayout.CornerWidth(): number
	return menuSize() * 2 + GAP
end

-- How far the square of menu buttons reaches in from the top-left corner.
function HudLayout.CornerSize(): number
	return EDGE + HudLayout.CornerWidth()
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

return HudLayout
