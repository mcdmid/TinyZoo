--!strict
-- Studio-only "Dev" dropdown with test buttons. Never shown in a live game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local AnimalCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimalCatalog"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local GachaReveal = require(script.Parent:WaitForChild("GachaReveal"))

local DevPanel = {}

function DevPanel.Start()
	if not RunService:IsStudio() then
		return
	end

	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DevAction") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "DevPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = Instance.new("TextButton")
	toggle.Name = "Toggle"
	toggle.AnchorPoint = Vector2.new(1, 0)
	toggle.Position = UDim2.new(1, -96, 0, 16) -- left of Settings (Studio only)
	toggle.Size = UDim2.new(0, 120, 0, 40)
	toggle.BackgroundColor3 = Theme.Accent
	toggle.Font = Theme.Font
	toggle.TextColor3 = Color3.new(1, 1, 1)
	toggle.TextScaled = true
	toggle.Text = "Dev ▼"
	toggle.Parent = gui
	Theme.Round(toggle, 10)

	local list = Instance.new("Frame")
	list.Name = "List"
	list.AnchorPoint = Vector2.new(1, 0)
	list.Position = UDim2.new(1, -96, 0, 62)
	list.Size = UDim2.new(0, 200, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundColor3 = Theme.Panel
	list.Visible = false
	list.Parent = gui
	Theme.Round(list, 10)
	Theme.Stroke(list, 2)

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = list

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local order = 0
	local function addButton(text: string, onClick: () -> ())
		order += 1
		local button = Instance.new("TextButton")
		button.Name = "DevButton" .. order
		button.LayoutOrder = order
		button.Size = UDim2.new(1, 0, 0, 34)
		button.BackgroundColor3 = Color3.new(1, 1, 1)
		button.Font = Theme.Font
		button.TextColor3 = Theme.Text
		button.TextScaled = true
		button.Text = text
		button.Parent = list
		Theme.Round(button, 8)
		button.Activated:Connect(onClick)
	end

	for _, amount in Config.Dev.CoinButtons do
		addButton(("+%s coins"):format(tostring(amount)), function()
			remote:FireServer("AddCoins", amount)
		end)
	end
	if Config.Dev.AnimalShowcase then
		addButton("Animal showcase", function()
			remote:FireServer("Teleport", "Showcase")
		end)
		addButton("Back to the zoo", function()
			remote:FireServer("Teleport", "Zoo")
		end)
	end
	addButton("Economy report", function()
		remote:FireServer("EconomyReport")
	end)
	addButton("Gift again", function()
		remote:FireServer("GiftAgain")
	end)
	addButton("Summon VIP", function()
		remote:FireServer("SummonVip")
	end)
	addButton("Send VIP home", function()
		remote:FireServer("EndVip")
	end)
	addButton("Back after 5 hours", function()
		remote:FireServer("TestAway")
	end)
	addButton("Book: fill a page", function()
		remote:FireServer("BookPage")
	end)
	-- Plays the gacha's crate reveal without spinning: each click shows the next rarity.
	local shows = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
	local nextShow, showing = 1, false
	addButton("Crate reveal", function()
		if showing then
			return
		end
		showing = true
		local rarity = shows[nextShow]
		nextShow = nextShow % #shows + 1
		local picks: { AnimalCatalog.Animal } = {}
		for _, a in AnimalCatalog do
			if a.Rarity == rarity then
				table.insert(picks, a)
			end
		end
		local pick = picks[math.random(#picks)]
		local screen = Instance.new("ScreenGui")
		screen.Name = "RevealTest"
		screen.IgnoreGuiInset = true
		screen.DisplayOrder = 11
		screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- like Popup, or the backdrop covers everything
		screen.Parent = player:WaitForChild("PlayerGui")
		GachaReveal.Play(screen, { Id = pick.Id, Name = pick.Name, Rarity = rarity, New = true })
		screen:Destroy()
		showing = false
	end)
	addButton("Test stamp", function()
		remote:FireServer("TestStamp")
	end)
	-- Two taps, so a stray click can't throw a zoo away.
	local armed = false
	addButton("Wipe save", function() end)
	local wipeButton = list:FindFirstChild("DevButton" .. order) :: TextButton
	wipeButton.Activated:Connect(function()
		if armed then
			remote:FireServer("WipeSave")
			return
		end
		armed = true
		wipeButton.Text = "Tap again to wipe"
		wipeButton.BackgroundColor3 = Color3.fromRGB(255, 214, 204)
		task.delay(3, function()
			armed = false
			wipeButton.Text = "Wipe save"
			wipeButton.BackgroundColor3 = Color3.new(1, 1, 1)
		end)
	end)

	-- Saving on/off, so it's clear whether a test will be remembered.
	order += 1
	local status = Instance.new("TextLabel")
	status.LayoutOrder = order
	status.Size = UDim2.new(1, 0, 0, 26)
	status.BackgroundTransparency = 1
	status.Font = Theme.Font
	status.TextScaled = true
	status.Parent = list
	local function showSaving()
		local saving = player:GetAttribute("Saving")
		status.Text = if saving == true then "💾 Saving: on"
			elseif saving == false then "💾 Saving: off" else "💾 Loading…"
		status.TextColor3 = if saving == false then Color3.fromRGB(196, 92, 72) else Theme.Text
	end
	player:GetAttributeChangedSignal("Saving"):Connect(showSaving)
	showSaving()

	toggle.Activated:Connect(function()
		list.Visible = not list.Visible
		toggle.Text = if list.Visible then "Dev ▲" else "Dev ▼"
	end)
end

return DevPanel
