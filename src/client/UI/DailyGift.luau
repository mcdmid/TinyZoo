--!strict
-- The daily gift: a wrapped present button on the left (under the coins) while today's gift
-- is waiting. Tap it, tap the present, and it pops open: x2 zoo income for a few minutes, or
-- lucky spins in one of your enclosures. A little chip under the buttons counts down what's
-- running (the zoo boost's time, or the lucky spins left).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local DailyGift = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DailyGift") :: RemoteFunction

-- A cosy wrapped box: berry paper, a sunny ribbon cross and a two-loop bow.
function DailyGift.Present(parent: Instance, size: number): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Present"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	holder.Parent = parent
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.fromScale(0.5, 1)
	box.Size = UDim2.fromScale(0.86, 0.66)
	box.BackgroundColor3 = Theme.Berry
	box.Parent = holder
	Theme.Round(box, math.floor(size * 0.12))
	Theme.Stroke(box, math.max(2, math.floor(size / 30)), Color3.new(1, 1, 1))
	local lid = Instance.new("Frame")
	lid.Name = "Lid"
	lid.AnchorPoint = Vector2.new(0.5, 1)
	lid.Position = UDim2.fromScale(0.5, 0.4)
	lid.Size = UDim2.fromScale(0.96, 0.2)
	lid.BackgroundColor3 = Theme.Berry:Lerp(Color3.new(1, 1, 1), 0.15)
	lid.ZIndex = 2
	lid.Parent = holder
	Theme.Round(lid, math.floor(size * 0.08))
	Theme.Stroke(lid, math.max(2, math.floor(size / 30)), Color3.new(1, 1, 1))
	for _, wrap in { box, lid } do
		local band = Instance.new("Frame")
		band.AnchorPoint = Vector2.new(0.5, 0)
		band.Position = UDim2.fromScale(0.5, 0)
		band.Size = UDim2.fromScale(0.18, 1)
		band.BackgroundColor3 = Theme.Sun
		band.BorderSizePixel = 0
		band.ZIndex = wrap.ZIndex
		band.Parent = wrap
	end
	for _, side in { -1, 1 } do
		local loop = Instance.new("Frame")
		loop.AnchorPoint = Vector2.new(0.5, 1)
		loop.Position = UDim2.new(0.5, side * size * 0.13, 0.22, 0)
		loop.Size = UDim2.fromOffset(size * 0.26, size * 0.18)
		loop.Rotation = side * 25
		loop.BackgroundColor3 = Theme.Sun
		loop.ZIndex = 2
		loop.Parent = lid
		Theme.Round(loop, 999)
		Theme.Stroke(loop, math.max(2, math.floor(size / 40)), Color3.new(1, 1, 1))
	end
	return holder
end

local function describe(gift: { [string]: any }): (string, string)
	if gift.Kind == "Income" then
		return ("x%d zoo income!"):format(gift.Multiplier or 2),
			("Every coin your visitors pay is doubled for %d minutes. Go and watch them!"):format(gift.Minutes or 5)
	end
	return "Lucky spins!",
		("For the next %d minutes every spin has extra luck: rarer animals are more likely 🍀 Go and spin!"):format(gift.Minutes or 5)
end

local function open()
	local popup = Popup.Open("DailyGiftMenu", 460, 380, { Title = "Daily gift", TitleColor = Theme.Berry })
	local panel = popup.Panel
	local title = Theme.Label(panel, "A present for your zoo!", UDim2.new(1, -60, 0, 36), UDim2.fromOffset(30, 34))
	Theme.MaxText(title, 28)
	local body = Theme.Body(panel, "Tap the present to open it.", 18, UDim2.new(1, -60, 0, 60), UDim2.fromOffset(30, 250))
	local tap = Instance.new("TextButton")
	tap.Text = ""
	tap.BackgroundTransparency = 1
	tap.AnchorPoint = Vector2.new(0.5, 0)
	tap.Position = UDim2.new(0.5, 0, 0, 84)
	tap.Size = UDim2.fromOffset(150, 150)
	tap.Parent = panel
	local present = DailyGift.Present(tap, 150)
	local scale = Instance.new("UIScale")
	scale.Parent = present
	-- A gentle wiggle while it waits.
	local wiggle = TweenService:Create(present, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 4 })
	present.Rotation = -4
	wiggle:Play()
	local busy = false
	tap.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		wiggle:Cancel()
		present.Rotation = 0
		local ok, gift = remote:InvokeServer("Open")
		if not ok then
			Popup.Toast(gift or "Couldn't open it just now.")
			busy = false
			return
		end
		Sounds.Reveal("Epic")
		local lid = present:FindFirstChild("Lid") :: Frame
		TweenService:Create(lid, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(0.75, 0.05),
			Rotation = 30,
		}):Play()
		TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.1 }):Play()
		local head, text = describe(gift)
		title.Text = head
		title.TextColor3 = Theme.Berry:Lerp(Theme.Text, 0.4)
		body.Text = text
		local done = Theme.Button(panel, "Lovely!", Theme.ButtonGreen, UDim2.fromOffset(200, 56), UDim2.new(0.5, -100, 1, -40))
		done.AnchorPoint = Vector2.new(0, 0.5)
		done.Activated:Connect(function()
			popup:Close()
		end)
	end)
end

local function clock(seconds: number): string
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

function DailyGift.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "DailyGift"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = -1 -- under the HUD's wishes card when it drops down
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The 4th round menu button (HudLayout places them), no labels under them.
	local button = Theme.IconButton(gui, "", nil, Theme.ButtonCream, 60)
	HudLayout.Dock(gui, button, 4)
	button.Name = "Gift"
	local icon = DailyGift.Present(button, 40)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	-- A little bounce now and then so it gets noticed.
	local bounce = TweenService:Create(icon, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 8 })
	bounce:Play()
	button.Activated:Connect(function()
		if player:GetAttribute("GiftReady") ~= true then
			local left = 86400 - os.time() % 86400
			Popup.Toast(("🎁 Your next present arrives in %dh %02dm."):format(left // 3600, (left % 3600) // 60))
			return
		end
		if not player.PlayerGui:FindFirstChild("DailyGiftMenu") then
			open()
		end
	end)
	-- Always in the row; faded (and still) until today's present is ready.
	local function refresh()
		local ready = player:GetAttribute("GiftReady") == true
		button.BackgroundTransparency = if ready then 0 else 0.35
		for _, d in icon:GetDescendants() do
			if d:IsA("GuiObject") then
				d:SetAttribute("BaseT", d:GetAttribute("BaseT") or d.BackgroundTransparency)
				d.BackgroundTransparency = if ready then d:GetAttribute("BaseT") :: number else math.min(1, (d:GetAttribute("BaseT") :: number) + 0.45)
			end
		end
		if ready then
			bounce:Play()
		else
			bounce:Cancel()
			icon.Rotation = 0
		end
	end
	player:GetAttributeChangedSignal("GiftReady"):Connect(refresh)
	refresh()

	-- What's running now.
	local chip = Theme.Chip(gui, "", Theme.Sun, 17)
	-- On touch it's exactly as wide as the two menu buttons above it (Cam, 22 Dec), so the words
	-- are shorter there and shrink to fit. Two boosts at once go on two lines.
	local touch = Theme.IsTouch()
	Theme.MaxText(chip, 17)
	local function size(lines: number)
		chip.AutomaticSize = if touch then Enum.AutomaticSize.None else Enum.AutomaticSize.X
		chip.TextScaled = touch
		chip.Size = if touch then UDim2.fromOffset(HudLayout.CornerWidth(), 8 + 22 * lines) else UDim2.fromOffset(0, 31)
		Theme.Pad(chip, if touch then 3 else 0, if touch then 8 else 12)
	end
	HudLayout.Watch(function()
		touch = Theme.IsTouch()
		chip.Position = if touch then UDim2.fromOffset(8, HudLayout.CornerSize() + 10) else UDim2.fromOffset(20, 304)
		size(1)
	end)
	chip.Visible = false
	task.spawn(function()
		while gui.Parent do
			local untilTime = player:GetAttribute("ZooBoostUntil")
			local left = if type(untilTime) == "number" then untilTime - os.time() else 0
			local rolls = player:GetAttribute("LuckyRolls")
			local luckUntil = player:GetAttribute("LuckBoostUntil")
			local luckLeft = if type(luckUntil) == "number" then luckUntil - os.time() else 0
			size(1)
			if luckLeft > 0 and left > 0 then
				size(2)
				chip.Text = (if touch then "🍀 lucky %s\n💰 x%d  %s" else "🍀 lucky %s  ·  💰 x%d %s"):format(clock(luckLeft), Config.DailyGift.IncomeMultiplier, clock(left))
				chip.BackgroundColor3 = Theme.Leaf
				chip.Visible = true
			elseif luckLeft > 0 then
				chip.Text = (if touch then "🍀 lucky %s" else "🍀 lucky spins  %s"):format(clock(luckLeft))
				chip.BackgroundColor3 = Theme.Leaf
				chip.Visible = true
			elseif left > 0 then
				chip.Text = (if touch then "💰 x%d  %s" else "💰 x%d income  %s"):format(Config.DailyGift.IncomeMultiplier, clock(left))
				chip.BackgroundColor3 = Theme.Sun
				chip.Visible = true
			elseif type(rolls) == "number" and rolls > 0 then
				local pen = player:GetAttribute("LuckyPen")
				chip.Text = if touch then ("🍀 %d spin%s"):format(rolls, if rolls == 1 then "" else "s")
					else ("🍀 %d lucky spin%s · %s"):format(rolls, if rolls == 1 then "" else "s", tostring(pen or "enclosure"))
				chip.BackgroundColor3 = Theme.Leaf
				chip.Visible = true
			else
				chip.Visible = false
			end
			task.wait(1)
		end
	end)
end

return DailyGift
