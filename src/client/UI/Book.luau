--!strict
-- The collection book (Cam's plan): a 📖 button beside the shop. A page per zone with its 10
-- animals; ones you haven't found yet are dark silhouettes. Finding all 10 lets you claim a
-- coin reward. Arrows (or the zone dots) turn the pages.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))

local Book = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Book") :: RemoteFunction

local CARD_W, CARD_H, GAP = 132, 172, 12
local RARITY_ORDER = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }

type Entry = { Id: string, Name: string, Rarity: string }

-- Zones in order, each with its animals from Common to Legendary.
local zones: { string } = {}
local byZone: { [string]: { Entry } } = {}
for _, a in AnimalCatalog do
	if not byZone[a.Zone] then
		byZone[a.Zone] = {}
		table.insert(zones, a.Zone)
	end
	table.insert(byZone[a.Zone], { Id = a.Id, Name = a.Name, Rarity = a.Rarity })
end
table.sort(zones)
for _, list in byZone do
	table.sort(list, function(a: Entry, b: Entry)
		return (RARITY_ORDER[a.Rarity] or 0) < (RARITY_ORDER[b.Rarity] or 0)
	end)
end

-- "09_BambooForest" -> "Bamboo Forest"
local function zoneName(zone: string): string
	local name = zone:gsub("^%d+_", "")
	name = name:gsub("(%l)(%u)", "%1 %2")
	return name
end

local function reward(zone: string): number
	return Economy.Nice(Economy.SpinCost(zone) * Config.Book.RewardSpins)
end

local function open(startZone: number?)
	local ok, info = remote:InvokeServer("Get")
	if not ok or type(info) ~= "table" then
		Popup.Toast(if type(info) == "string" then info else "The book is still loading.")
		return
	end
	local found: { [string]: boolean } = {}
	for _, id in info.Found do
		found[id] = true
	end
	local rewarded: { [string]: boolean } = {}
	for _, zone in info.Rewarded do
		rewarded[zone] = true
	end

	local width = 5 * CARD_W + 4 * GAP + 48
	local popup = Popup.Open("BookMenu", width, 2 * CARD_H + GAP + 236, { Title = "Collection book 📖", TitleColor = Theme.Leaf })
	local panel = popup.Panel

	local total = 0
	for _ in found do
		total += 1
	end
	local count = Theme.Body(panel, ("%d / %d animals found"):format(total, #AnimalCatalog), 17, UDim2.new(1, -260, 0, 30), UDim2.fromOffset(230, 30))
	count.TextXAlignment = Enum.TextXAlignment.Right

	-- Page header: ◀  Garden 7/10  ▶
	local prev = Theme.Button(panel, "‹", Theme.ButtonCream, UDim2.fromOffset(60, 52), UDim2.fromOffset(24, 70))
	local nextB = Theme.Button(panel, "›", Theme.ButtonCream, UDim2.fromOffset(60, 52), UDim2.new(1, -84, 0, 70))
	local title = Theme.Label(panel, "", UDim2.new(1, -200, 0, 52), UDim2.fromOffset(100, 70))
	Theme.MaxText(title, 30)

	local page = Instance.new("Frame")
	page.BackgroundColor3 = Theme.PanelDeep
	page.Position = UDim2.fromOffset(16, 132)
	page.Size = UDim2.new(1, -32, 0, 2 * CARD_H + GAP + 16)
	page.Parent = panel
	Theme.Round(page, 20)
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(CARD_W, CARD_H)
	grid.CellPadding = UDim2.fromOffset(GAP, GAP)
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.VerticalAlignment = Enum.VerticalAlignment.Center
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = page

	local footer = Instance.new("Frame")
	footer.BackgroundTransparency = 1
	footer.Position = UDim2.new(0, 24, 1, -82)
	footer.Size = UDim2.new(1, -48, 0, 60)
	footer.Parent = panel

	local index = startZone or 1
	local show: (number) -> ()

	local function card(order: number, e: Entry)
		local have = found[e.Id] == true
		local frame = Theme.CardFrame(page)
		frame.LayoutOrder = order
		local well = Theme.PreviewWell(frame, UDim2.new(1, -16, 0, 104), UDim2.fromOffset(8, 8))
		local vp = ModelView.Animal(well, e.Id)
		if not have then
			vp.ImageColor3 = Theme.Silhouette
			vp.ImageTransparency = 0.15
		end
		local name = Theme.Label(frame, if have then e.Name else "???", UDim2.new(1, -12, 0, 26), UDim2.fromOffset(6, 114))
		Theme.MaxText(name, 18, 11)
		local chip = Theme.Chip(frame, e.Rarity, Theme.Rarity[e.Rarity] or Theme.PanelDeep, 13)
		chip.AnchorPoint = Vector2.new(0.5, 0)
		chip.Position = UDim2.new(0.5, 0, 0, 142)
	end

	local function footerFor(zone: string, have: number, size: number)
		for _, child in footer:GetChildren() do
			child:Destroy()
		end
		local amount = Economy.Format(reward(zone))
		if rewarded[zone] then
			local done = Theme.Body(footer, "Page complete ✓  Reward collected. Well done!", 19, UDim2.fromScale(1, 1), UDim2.new())
			done.TextColor3 = Theme.Text
		elseif have >= size then
			local claim = Theme.Button(footer, "Claim reward: " .. amount, Theme.Leaf, UDim2.new(0, 360, 1, 0), UDim2.new(0.5, -180, 0, 0))
			Theme.CoinText(claim, "Claim reward: " .. amount)
			claim.Activated:Connect(function()
				local got, result = remote:InvokeServer("Claim", zone)
				if got then
					rewarded[zone] = true
					Popup.Toast(("📖 %s page complete! +%s coins"):format(zoneName(zone), Economy.Format(result)))
					show(index)
				else
					Popup.Toast(tostring(result))
				end
			end)
		else
			local hint = Theme.Body(footer, ("Find all %d to earn %s coins 🎁"):format(size, amount), 19, UDim2.fromScale(1, 1), UDim2.new())
			hint.TextColor3 = Theme.TextSoft
		end
	end

	show = function(i: number)
		index = (i - 1) % #zones + 1
		local zone = zones[index]
		local list = byZone[zone]
		for _, child in page:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local have = 0
		for order, e in list do
			if found[e.Id] then
				have += 1
			end
			card(order, e)
		end
		title.Text = ("%d. %s   %d/%d"):format(index, zoneName(zone), have, #list)
		footerFor(zone, have, #list)
	end

	prev.Activated:Connect(function()
		show(index - 1)
	end)
	nextB.Activated:Connect(function()
		show(index + 1)
	end)
	show(index)
end

-- Opens on the first page with a reward waiting, otherwise the Garden.
local function firstPage(player: Player): number?
	if player:GetAttribute("BookReward") == nil then
		return nil
	end
	local ok, info = remote:InvokeServer("Get")
	if not ok or type(info) ~= "table" then
		return nil
	end
	local found: { [string]: boolean } = {}
	for _, id in info.Found do
		found[id] = true
	end
	for i, zone in zones do
		if not table.find(info.Rewarded, zone) then
			local all = true
			for _, e in byZone[zone] do
				if not found[e.Id] then
					all = false
					break
				end
			end
			if all then
				return i
			end
		end
	end
	return nil
end

function Book.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "BookButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = -1
	gui.Parent = player:WaitForChild("PlayerGui")
	local button = Theme.IconButton(gui, "📖", nil, Theme.Leaf, 60)
	HudLayout.Dock(gui, button, 3)

	-- A little red dot while a page's reward is waiting.
	local dot = Instance.new("TextLabel")
	dot.Name = "RewardDot"
	dot.Size = UDim2.fromOffset(24, 24)
	dot.Position = UDim2.new(1, -18, 0, -4)
	dot.BackgroundColor3 = Theme.Peach
	dot.FontFace = Theme.TitleFace
	dot.TextSize = 16
	dot.TextColor3 = Color3.new(1, 1, 1)
	dot.Text = "!"
	dot.ZIndex = 5
	dot.Parent = button
	Theme.Round(dot, 999)
	local function refresh()
		dot.Visible = player:GetAttribute("BookReward") ~= nil
	end
	player:GetAttributeChangedSignal("BookReward"):Connect(function()
		if player:GetAttribute("BookReward") ~= nil and not dot.Visible then
			Popup.Toast("📖 You've found every animal on a page! Open your book to claim the reward.")
		end
		refresh()
	end)
	refresh()

	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("BookMenu") then
			open(firstPage(player))
		end
	end)
end

return Book
