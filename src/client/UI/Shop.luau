--!strict
-- The Robux shop (Cam, 17 Dec): a 🛍 button on the left, beside the gift and passport. It
-- opens cosy cards in a row that scrolls sideways: the Starter pack (once), the VIP visitor,
-- Auto-roll and the decor packs (Config.DecorPacks). Until Cam
-- puts the real ids in Config, the live game says "coming soon"; Studio hands them over
-- for free so they can be tested (ShopService "StudioBuy").

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local AnimalCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimalCatalog"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local PackItems = require(script.Parent:WaitForChild("PackItems"))
local VipOdds = require(script.Parent:WaitForChild("VipOdds"))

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

-- Roblox's paid random items rule (Cam, 20 Dec): where the player's region restricts paid
-- random items, don't sell the VIP visitor. Its doubled coins can buy gacha spins, so it
-- counts as an indirect way to pay Robux for random animals. Checked once; if the check
-- fails, play safe and treat the region as restricted (except in Studio).
local randomItemsRestricted: boolean? = nil
local function paidRandomRestricted(): boolean
	if randomItemsRestricted == nil then
		local ok, info = pcall(function()
			return game:GetService("PolicyService"):GetPolicyInfoForPlayerAsync(Players.LocalPlayer)
		end)
		randomItemsRestricted = if ok and info then info.ArePaidRandomItemsRestricted == true else not RunService:IsStudio()
	end
	return randomItemsRestricted :: boolean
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

-- Buy one of the decor packs (the Build menu's Packs tab uses this too).
function Shop.BuyPack(key: string)
	local pass = (Config.GamePasses :: any)[key]
	if pass then
		buy(key, pass.Id, true, function() end)
	end
end

local function open(): ()
	local player = Players.LocalPlayer
	local popup = Popup.Open("ShopMenu", 3 * CARD_W + 4 * 18, CARD_H + 126, { Title = "Shop 🛍", TitleColor = Theme.Berry })
	local panel = popup.Panel
	local row = Instance.new("ScrollingFrame")
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(18, 56)
	row.Size = UDim2.new(1, -36, 0, CARD_H + 16)
	row.ScrollingDirection = Enum.ScrollingDirection.X
	row.AutomaticCanvasSize = Enum.AutomaticSize.X
	row.CanvasSize = UDim2.new()
	row.ScrollBarThickness = 8
	row.ScrollBarImageColor3 = Theme.TextSoft
	row.HorizontalScrollBarInset = Enum.ScrollBarInset.Always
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

	-- VIP visitor: buy as often as you like. Who comes is random, so the odds are on the card and
	-- one tap away in full (Roblox's paid random items rules).
	do
		local vipUntil = player:GetAttribute("VipUntil")
		local vipLeft = if type(vipUntil) == "number" then math.max(0, vipUntil - os.time()) else 0
		local vipHeld = player:GetAttribute("VipLeft")
		local blocked = paidRandomRestricted()
		local function invite()
			buy("Vip", Config.Vip.ProductId, false, close)
		end
		local frame = Theme.CardFrame(row)
		frame.LayoutOrder = 2
		frame.Size = UDim2.fromOffset(CARD_W, CARD_H)
		local icon = Theme.Label(frame, "⭐", UDim2.new(1, 0, 0, 48), UDim2.fromOffset(0, 8))
		icon.TextSize = 44
		local name = Theme.Label(frame, "VIP visitor", UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 58))
		Theme.MaxText(name, 26)
		local body = Theme.Body(frame, ("Tours your zoo for %d minutes and doubles every coin it earns!"):format(Config.Vip.Minutes),
			15, UDim2.new(1, -20, 0, 60), UDim2.fromOffset(10, 90))
		body.TextYAlignment = Enum.TextYAlignment.Top
		local note = Theme.Body(frame, VipOdds.Summary(), 14, UDim2.new(1, -16, 0, 56), UDim2.fromOffset(8, 152))
		note.TextColor3 = Theme.Text
		if blocked then
			note.Text ..= "\nNot available in your region."
		elseif vipLeft > 0 then
			note.Text ..= ("\nHere now: %d min left. Buying more adds time."):format(math.ceil(vipLeft / 60))
		elseif type(vipHeld) == "number" and vipHeld > 0 then
			note.Text ..= ("\n%d min saved for your own zoo."):format(math.ceil(vipHeld / 60))
		end
		local see = Theme.Button(frame, "VIP odds", Theme.ButtonCream, UDim2.new(1, -28, 0, 50), UDim2.new(0, 14, 1, -116))
		Theme.MaxText(see, 22)
		see.Activated:Connect(function()
			popup:Close()
			VipOdds.Open({ OnBuy = if blocked then nil else invite, OnBack = open })
		end)
		local button = Theme.Button(frame, if blocked then "Unavailable" else ("R$ %d"):format(Config.Vip.Price),
			if blocked then Theme.ButtonCream else Theme.Sun, UDim2.new(1, -28, 0, 52), UDim2.new(0, 14, 1, -60))
		button.AutoButtonColor = not blocked
		button.Activated:Connect(function()
			if not blocked then
				invite()
			end
		end)
	end

	-- Auto-roll.
	local owned = player:GetAttribute("Pass_AutoRoll") == true
	card(3, "🔁", "Auto-roll",
		"The gacha spins by itself! It stops when the enclosure's full or your coins run out. Works in every enclosure, forever.",
		Theme.Lilac, if owned then "Owned ✓" else ("R$ %d"):format(Config.GamePasses.AutoRoll.Price), not owned, function()
			buy("AutoRoll", Config.GamePasses.AutoRoll.Id, true, close)
		end)

	-- Decor packs: pieces show up in Build > Packs, free to place once owned.
	-- Each pack is one packaged card; "See items" shows what's inside (Cam, 21 Dec).
	for i, pack in Config.DecorPacks do
		local have = PackItems.Owned(pack)
		local frame = Theme.CardFrame(row)
		frame.LayoutOrder = 3 + i
		frame.Size = UDim2.fromOffset(CARD_W, CARD_H)
		PackItems.Picture(frame, pack, 112, UDim2.new(0.5, -56, 0, 8))
		local name = Theme.Label(frame, pack.Name .. " pack", UDim2.new(1, -20, 0, 28), UDim2.fromOffset(10, 122))
		Theme.MaxText(name, 24)
		local body = Theme.Body(frame, pack.Blurb, 15, UDim2.new(1, -20, 0, 62), UDim2.fromOffset(10, 150))
		body.TextYAlignment = Enum.TextYAlignment.Top
		local see = Theme.Button(frame, "See items", Theme.ButtonCream, UDim2.new(1, -28, 0, 50), UDim2.new(0, 14, 1, -116))
		Theme.MaxText(see, 22)
		see.Activated:Connect(function()
			popup:Close()
			PackItems.Open(pack, {
				OnBuy = function()
					Shop.BuyPack(pack.Key)
				end,
				OnBack = open,
			})
		end)
		local color = if have then Theme.ButtonCream elseif i == 1 then Theme.Berry else Theme.Leaf
		local buyButton = Theme.Button(frame, if have then "Owned ✓" else ("R$ %d"):format(PackItems.Price(pack)), color,
			UDim2.new(1, -28, 0, 52), UDim2.new(0, 14, 1, -60))
		buyButton.Activated:Connect(function()
			if not have then
				close()
				Shop.BuyPack(pack.Key)
			end
		end)
	end
end

function Shop.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "ShopButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = -1
	gui.Parent = player:WaitForChild("PlayerGui")
	local button = Theme.IconButton(gui, "🛍", nil, Theme.Berry, 60)
	HudLayout.Dock(gui, button, 2)
	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("ShopMenu") then
			open()
		end
	end)

	-- Little thank-yous when something arrives. The save loading on join sets these too, so
	-- they only count a few seconds after it has loaded (Cam, 22 Dec: once, not every launch).
	local ready = false
	local function whenLoaded()
		task.delay(4, function()
			ready = true
		end)
	end
	if player:GetAttribute("Coins") ~= nil then
		whenLoaded()
	else
		local conn: RBXScriptConnection
		conn = player:GetAttributeChangedSignal("Coins"):Connect(function()
			conn:Disconnect()
			whenLoaded()
		end)
	end
	local lastPack = player:GetAttribute("StarterPack")
	player:GetAttributeChangedSignal("StarterPack"):Connect(function()
		local now = player:GetAttribute("StarterPack")
		if ready and type(now) == "number" and now > (if type(lastPack) == "number" then lastPack else 0) then
			Popup.Toast(if player:GetAttribute("TutorialDone") == true
				then "🎁 Your starter pack is here! Tap Build, then Enclosures, to place it."
				else "🎁 Your starter pack is here! It'll be in the Build menu once Nikki's shown you round.")
		end
		lastPack = now
	end)
	local lastVip = player:GetAttribute("VipUntil")
	player:GetAttributeChangedSignal("VipUntil"):Connect(function()
		local now = player:GetAttribute("VipUntil")
		if ready and type(now) == "number" and now > (if type(lastVip) == "number" then lastVip else 0) then
			Popup.Toast("⭐ A VIP is on the way! Double coins while they're here.")
		end
		lastVip = now
	end)
	-- A pack's pass is checked on every join (nothing, then true): only a change from false
	-- to true is a purchase, so the thank-you shows once (Cam, 22 Dec).
	for _, pack in Config.DecorPacks do
		local key = "Pass_" .. pack.Key
		local was = player:GetAttribute(key)
		player:GetAttributeChangedSignal(key):Connect(function()
			local now = player:GetAttribute(key)
			if now == true and was == false then
				Popup.Toast(("%s %s pack is yours! Find it in Build, then Packs."):format(pack.Icon, pack.Name))
			end
			was = now
		end)
	end
end

return Shop
