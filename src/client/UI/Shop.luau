--!strict
-- The Robux shop (Cam, 17 Dec): a 🛍 button on the left, beside the gift and passport. It
-- opens three cosy cards: the Starter pack (once), the VIP visitor and Auto-roll. Until Cam
-- puts the real ids in Config, the live game says "coming soon"; Studio hands them over
-- for free so they can be tested (ShopService "StudioBuy").

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local AnimalCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimalCatalog"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local Shop = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Shop") :: RemoteFunction

local CARD_W, CARD_H = 228, 330

local RARITY_ORDER = { Legendary = 1, Epic = 2, Rare = 3, Uncommon = 4, Common = 5 }

-- "Sunflower Owl (Epic), Tulip-shell Tortoise (Rare)..." for the starter pack's card.
local function starterAnimals(): string
	type Entry = { Name: string, Rarity: string }
	local parts: { Entry } = {}
	for _, id in Config.StarterPack.Animals do
		for _, a in AnimalCatalog do
			if a.Id == id then
				table.insert(parts, { Name = a.Name, Rarity = a.Rarity })
			end
		end
	end
	table.sort(parts, function(a: Entry, b: Entry)
		return (RARITY_ORDER[a.Rarity] or 9) < (RARITY_ORDER[b.Rarity] or 9)
	end)
	local lines = {}
	for _, p in parts do
		table.insert(lines, ("%s (%s)"):format(p.Name, p.Rarity))
	end
	return table.concat(lines, ", ")
end

local function buy(item: string, id: number, isPass: boolean, onDone: () -> ())
	local player = Players.LocalPlayer
	if id ~= 0 then
		if isPass then
			MarketplaceService:PromptGamePassPurchase(player, id)
		else
			MarketplaceService:PromptProductPurchase(player, id)
		end
		onDone()
	elseif RunService:IsStudio() then
		local ok, msg = remote:InvokeServer("StudioBuy", item)
		if msg then
			Popup.Toast(if ok then msg else tostring(msg))
		end
		onDone()
	else
		Popup.Toast("That's not in the shop yet. Coming soon!")
	end
end

local function open()
	local player = Players.LocalPlayer
	local popup = Popup.Open("ShopMenu", 3 * CARD_W + 4 * 18, CARD_H + 110, { Title = "Shop 🛍", TitleColor = Theme.Berry })
	local panel = popup.Panel
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(18, 56)
	row.Size = UDim2.new(1, -36, 0, CARD_H)
	row.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 18)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row

	local function card(order: number, icon: string, title: string, blurb: string, color: Color3, priceText: string, enabled: boolean, onBuy: () -> ())
		local frame = Theme.CardFrame(row)
		frame.LayoutOrder = order
		frame.Size = UDim2.fromOffset(CARD_W, CARD_H)
		local big = Theme.Label(frame, icon, UDim2.new(1, 0, 0, 64), UDim2.fromOffset(0, 12))
		big.TextSize = 54
		local name = Theme.Label(frame, title, UDim2.new(1, -20, 0, 32), UDim2.fromOffset(10, 80))
		Theme.MaxText(name, 26)
		local body = Theme.Body(frame, blurb, 16, UDim2.new(1, -28, 0, 136), UDim2.fromOffset(14, 114))
		body.TextWrapped = true
		body.TextYAlignment = Enum.TextYAlignment.Top
		local button = Theme.Button(frame, priceText, if enabled then color else Theme.ButtonCream, UDim2.new(1, -28, 0, 54), UDim2.new(0, 14, 1, -68))
		button.AutoButtonColor = enabled
		button.Activated:Connect(function()
			if enabled then
				onBuy()
			end
		end)
	end

	local close = function()
		popup:Close()
	end

	-- Starter pack: once only. After buying, it's waiting in the Build menu.
	local waiting = player:GetAttribute("StarterPack")
	local claimed = player:GetAttribute("StarterClaimed") == true
	local starterText = if type(waiting) == "number" and waiting > 0 then "In your Build menu"
		elseif claimed then "Owned ✓"
		else ("R$ %d"):format(Config.GamePasses.StarterPack.Price)
	card(1, "🎁", "Starter pack",
		"A Garden enclosure with 4 animals already inside: " .. starterAnimals() .. ". Once only!",
		Theme.Leaf, starterText, not claimed or RunService:IsStudio(), function()
			buy("StarterPack", Config.GamePasses.StarterPack.Id, true, close)
		end)

	-- VIP visitor: buy as often as you like.
	local vipUntil = player:GetAttribute("VipUntil")
	local vipLeft = if type(vipUntil) == "number" then math.max(0, vipUntil - os.time()) else 0
	local vipBlurb = ("A very important visitor tours your zoo for %d minutes. Every coin your zoo earns is doubled while they're here!"):format(Config.Vip.Minutes)
	if vipLeft > 0 then
		vipBlurb ..= ("\n\nHere now: %d min left. Buying more adds time."):format(math.ceil(vipLeft / 60))
	end
	card(2, "⭐", "VIP visitor", vipBlurb, Theme.Sun, ("R$ %d"):format(Config.Vip.Price), true, function()
		buy("Vip", Config.Vip.ProductId, false, close)
	end)

	-- Auto-roll.
	local owned = player:GetAttribute("Pass_AutoRoll") == true
	card(3, "🔁", "Auto-roll",
		"The gacha spins by itself! It stops when the enclosure's full or your coins run out. Works in every enclosure, forever.",
		Theme.Lilac, if owned then "Owned ✓" else ("R$ %d"):format(Config.GamePasses.AutoRoll.Price), not owned, function()
			buy("AutoRoll", Config.GamePasses.AutoRoll.Id, true, close)
		end)
end

function Shop.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "ShopButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = -1
	gui.Parent = player:WaitForChild("PlayerGui")
	local button = Theme.IconButton(gui, "🛍", "Shop", Theme.Berry, 60, UDim2.fromOffset(178, 212))
	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("ShopMenu") then
			open()
		end
	end)

	-- Little thank-yous when something arrives.
	local lastPack = player:GetAttribute("StarterPack")
	player:GetAttributeChangedSignal("StarterPack"):Connect(function()
		local now = player:GetAttribute("StarterPack")
		if type(now) == "number" and now > (if type(lastPack) == "number" then lastPack else 0) then
			Popup.Toast(if player:GetAttribute("TutorialDone") == true
				then "🎁 Your starter pack is here! Tap Build, then Enclosures, to place it."
				else "🎁 Your starter pack is here! It'll be in the Build menu once Nikki's shown you round.")
		end
		lastPack = now
	end)
	local lastVip = player:GetAttribute("VipUntil")
	player:GetAttributeChangedSignal("VipUntil"):Connect(function()
		local now = player:GetAttribute("VipUntil")
		if type(now) == "number" and now > (if type(lastVip) == "number" then lastVip else 0) then
			Popup.Toast("⭐ A VIP is on the way! Double coins while they're here.")
		end
		lastVip = now
	end)
end

return Shop
