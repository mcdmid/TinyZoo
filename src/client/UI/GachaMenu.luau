--!strict
-- The animal gacha: a reel of identical mystery crates (Cam, 23 Dec). Press Spin, the reel
-- whizzes past, slows down and lands on a crate, which flies out and opens (GachaReveal):
-- that's when you find out what you've won. Then it goes bouncing into the enclosure.
-- The Odds button lists every animal's exact chance (OddsMenu).
-- If the enclosure is already full, the reel then shows the four animals living there:
-- tap one to set it free and keep the new one, or release the new one for a few coins.
-- Ticked "Always release" rarities (per enclosure) skip the choice.
-- The round X in the corner closes it (collecting a won animal), and the Luck button opens
-- this zone's gacha luck (LuckMenu).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Luck = require(Shared:WaitForChild("Luck"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local LuckMenu = require(script.Parent:WaitForChild("LuckMenu"))
local OddsMenu = require(script.Parent:WaitForChild("OddsMenu"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))
local Crate = require(script.Parent:WaitForChild("Crate"))
local GachaReveal = require(script.Parent:WaitForChild("GachaReveal"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local spinRemote = remotes:WaitForChild("GachaSpin") :: RemoteFunction
local collectRemote = remotes:WaitForChild("GachaCollect") :: RemoteEvent
local chooseRemote = remotes:WaitForChild("GachaChoose") :: RemoteFunction

local GachaMenu = {}

local WIDTH, HEIGHT = 620, 444
local REEL_W, REEL_H = 572, 168
local REEL_Y = 58
local CARD_W, CARD_H, SPACING = 116, 146, 128
local START_INDEX, WIN_INDEX = 4, 36 -- which crate a spin starts on, and which it lands on
-- Only this many crates really exist. Each one that slides off the left comes back in on the
-- right, so a long spin costs a phone no more than a still reel.
local CRATES = 7

type Card = { Frame: Frame, View: ViewportFrame?, Scale: UIScale }

-- Behind an animal: a warm card with a soft dark glow and a faint shadow, so white animals stand
-- out as well as dark ones (Cam picked this look from a picture, 24 Dec).
local ANIMAL_CARD = Color3.fromRGB(240, 222, 190)
local GLOW_COLOR, SHADOW_COLOR = Color3.fromRGB(96, 66, 44), Color3.fromRGB(70, 44, 24)
local GLOW_RINGS, GLOW_OUT, GLOW_IN = 16, 118, 30
local SHADOWS = { { X = 4, Y = 6, Clear = 0.82 }, { X = 2, Y = 3, Clear = 0.78 } }

local function shade(holder: Frame, id: string)
	for i = 1, GLOW_RINGS do
		local k = (i - 1) / (GLOW_RINGS - 1) -- 0 at the outside, 1 in the middle
		local size = GLOW_OUT + (GLOW_IN - GLOW_OUT) * k
		local ring = Instance.new("Frame")
		ring.Name = "Glow"
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromOffset(math.min(size, CARD_W), size)
		ring.BorderSizePixel = 0
		ring.BackgroundColor3 = GLOW_COLOR
		ring.BackgroundTransparency = 0.986 - 0.048 * k
		ring.Parent = holder
		Theme.Round(ring, 999)
	end
	for _, s in SHADOWS do
		local shadow = ModelView.Animal(holder, id)
		shadow.Name = "Shadow"
		shadow.Position = UDim2.fromOffset(s.X, s.Y)
		shadow.ImageColor3 = SHADOW_COLOR
		shadow.ImageTransparency = s.Clear
	end
end

-- A card for an animal, or (with no animal) a mystery crate.
local function makeCard(parent: Instance, animal: AnimalCatalog.Animal?, index: number): Card
	local frame = Instance.new("Frame")
	frame.Name = "Card" .. index
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(CARD_W, CARD_H)
	frame.Position = UDim2.new(0, (index - 1) * SPACING + CARD_W / 2, 0.5, 0)
	frame.BackgroundColor3 = if animal then ANIMAL_CARD else Color3.fromRGB(255, 244, 206)
	frame.Parent = parent
	Theme.Round(frame, 18)
	Theme.Stroke(frame, 3, Theme.PanelStroke)
	-- A strip of rarity colour along the bottom. A crate has all five: it could be any of them.
	local stripe = Instance.new("Frame")
	stripe.Name = "Rarity"
	stripe.BackgroundColor3 = if animal then Theme.Rarity[animal.Rarity] or Theme.PanelStroke else Color3.new(1, 1, 1)
	stripe.AnchorPoint = Vector2.new(0.5, 1)
	stripe.Position = UDim2.new(0.5, 0, 1, -6)
	stripe.Size = UDim2.new(1, -20, 0, 10)
	stripe.Parent = frame
	Theme.Round(stripe, 999)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(6, 6)
	holder.Size = UDim2.new(1, -12, 1, -24)
	holder.Parent = frame
	local view: ViewportFrame? = nil
	if animal then
		shade(holder, animal.Id)
		view = ModelView.Animal(holder, animal.Id)
	else
		local mix = Instance.new("UIGradient")
		local colors = {}
		for i, rarity in Config.Rarities do
			colors[i] = ColorSequenceKeypoint.new((i - 1) / (#Config.Rarities - 1), Theme.Rarity[rarity])
		end
		mix.Color = ColorSequence.new(colors)
		mix.Parent = stripe
		view = Crate.View(holder)
	end
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	return { Frame = frame, View = view, Scale = scale }
end

local function easeOutQuart(t: number): number
	return 1 - (1 - t) ^ 4
end

function GachaMenu.Open(plot: number, penId: string?)
	local player = Players.LocalPlayer
	local pen = PenCatalog.ById[penId or ""] or PenCatalog.Pens[1]
	local pool: { AnimalCatalog.Animal } = {}
	for _, a in AnimalCatalog do
		if a.Zone == pen.Zone then
			table.insert(pool, a)
		end
	end
	if #pool == 0 then
		Popup.Toast("No animals for this zone yet.")
		return
	end

	-- Any of these could come out of a crate, so start downloading them all now.
	local ids = {}
	for i, a in pool do
		ids[i] = a.Id
	end
	ModelView.Load(ids)

	-- This zone's odds at the player's luck level (the Luck button below), plus the daily
	-- gift's extra luck while it lasts.
	local function luckLevel(): number
		return LuckMenu.Level(pen.Zone) + LuckMenu.Bonus(plot)
	end
	local weights = Luck.Weights(luckLevel())


	local popup = Popup.Open("GachaMenu", WIDTH, HEIGHT, { Title = pen.ZoneName .. " Gacha", TitleColor = Theme.Berry, CloseButton = true })
	local panel = popup.Panel

	local sub = Theme.Body(panel, "Add an animal to your " .. pen.Name, 17, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 28))
	sub.TextXAlignment = Enum.TextXAlignment.Left

	-- Animals of this zone resting in the Animal House can come back here.
	local stored = string.split(tostring(player:GetAttribute("Storage") or ""), ",")
	local fromHouse: { { Index: number, Animal: AnimalCatalog.Animal } } = {}
	for i, id in stored do
		for _, a in pool do
			if a.Id == id then
				table.insert(fromHouse, { Index = i, Animal = a })
			end
		end
	end
	if #fromHouse > 0 then
		sub.Size = UDim2.new(1, -300, 0, 24)
		local houseButton = Theme.Button(panel, ("🏠 Animal House (%d)"):format(#fromHouse), Theme.Sky, UDim2.fromOffset(230, 40), UDim2.new(1, -262, 0, 20))
		houseButton.ZIndex = 4
		houseButton.Activated:Connect(function()
			GachaMenu.OpenHouse(plot, fromHouse, function()
				popup:Close()
			end)
		end)
	end

	-- The reel window.
	local window = Instance.new("Frame")
	window.Name = "Reel"
	window.AnchorPoint = Vector2.new(0.5, 0)
	window.Position = UDim2.new(0.5, 0, 0, REEL_Y)
	window.Size = UDim2.fromOffset(REEL_W, REEL_H)
	window.BackgroundColor3 = Theme.PanelDeep
	window.ClipsDescendants = true
	window.Parent = panel
	Theme.Round(window, 22)
	Theme.Stroke(window, 3)

	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(0, (WIN_INDEX + CRATES) * SPACING, 1, 0)
	strip.ZIndex = 2
	strip.Parent = window

	-- Gold pointers above and below the middle of the reel.
	local pointers: { UIScale } = {}
	for _, top in { true, false } do
		local pointer = Instance.new("Frame")
		pointer.AnchorPoint = Vector2.new(0.5, 0.5)
		pointer.Size = UDim2.fromOffset(24, 24)
		pointer.Rotation = 45
		pointer.BackgroundColor3 = Theme.Sun
		pointer.Position = UDim2.new(0.5, 0, 0, if top then REEL_Y else REEL_Y + REEL_H)
		pointer.ZIndex = 3
		pointer.Parent = panel
		Theme.Round(pointer, 6)
		Theme.Stroke(pointer, 3, Color3.new(1, 1, 1))
		local kick = Instance.new("UIScale")
		kick.Parent = pointer
		table.insert(pointers, kick)
	end

	local result = Theme.Label(panel, "Who's moving in?", UDim2.new(1, -60, 0, 36), UDim2.fromOffset(30, REEL_Y + REEL_H + 14))
	Theme.MaxText(result, 27)
	-- Every animal's exact chance (a word on the button, not just a symbol: Roblox's rule).
	local oddsButton = Theme.Button(panel, "Odds", Theme.Sky, UDim2.fromOffset(84, 38), UDim2.new(1, -112, 0, REEL_Y + REEL_H + 13))
	oddsButton.ZIndex = 4
	Theme.Pad(oddsButton, 6, 10, 9, 10)
	oddsButton.Activated:Connect(function()
		OddsMenu.Open(plot, pen.Id)
	end)

	local state = "Ready" -- Ready, Spinning, Won, Choosing, Busy, Closed
	local backToReady: () -> ()
	local auto = false -- Auto-roll (game pass): keeps spinning until stopped
	local autoNext: () -> ()
	local setAuto: (boolean) -> ()
	-- The odds, so players always know their chances.
	local odds = Instance.new("Frame")
	odds.BackgroundTransparency = 1
	odds.Size = UDim2.new(1, -40, 0, 30)
	odds.Position = UDim2.fromOffset(20, REEL_Y + REEL_H + 58)
	odds.Parent = panel
	local oddsLayout = Instance.new("UIListLayout")
	oddsLayout.FillDirection = Enum.FillDirection.Horizontal
	oddsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	oddsLayout.Padding = UDim.new(0, 6)
	oddsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	oddsLayout.Parent = odds
	local function oddsChips()
		for _, child in odds:GetChildren() do
			if child ~= oddsLayout then
				child:Destroy()
			end
		end
		-- Each chip is also a switch (Cam, 16 Dec): tap a rarity to always release that rarity
		-- when this enclosure is full. A ticked chip shows a tick and a cocoa outline.
		local current = string.split(tostring(player:GetAttribute("AutoSell_" .. plot) or ""), ",")
		for i, rarity in Config.Rarities do
			local odd = ("%s %s%%"):format(rarity, tostring(weights[rarity] or 0))
			local chip = Theme.Chip(odds, odd, Theme.Rarity[rarity], 15)
			chip.LayoutOrder = i
			if table.find(Config.Gacha.AutoSellChoices, rarity) then
				local on = table.find(current, rarity) ~= nil
				local stroke = Instance.new("UIStroke")
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				stroke.Color = Theme.Text
				stroke.Thickness = 2.5
				stroke.Parent = chip
				local function paint()
					-- An auto-release chip says so plainly (Cam, 16 Dec round 4).
					chip.Text = if on then "✓ Auto-release" else odd
					stroke.Enabled = on
				end
				paint()
				local tap = Instance.new("TextButton")
				tap.BackgroundTransparency = 1
				tap.Text = ""
				tap.Size = UDim2.fromScale(1, 1)
				tap.Parent = chip
				tap.Activated:Connect(function()
					if state ~= "Ready" then
						return
					end
					on = not on
					paint()
					local bump = Instance.new("UIScale")
					bump.Scale = 0.9
					bump.Parent = chip
					local tween = TweenService:Create(bump, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 })
					tween.Completed:Once(function()
						bump:Destroy()
					end)
					tween:Play()
					task.spawn(function()
						chooseRemote:InvokeServer(plot, "AutoSell", rarity, on)
					end)
				end)
			end
		end
	end
	oddsChips()
	local autoHint = Theme.Body(panel, "Tap a rarity to release it when the enclosure is full, or any time on Auto", 14, UDim2.new(1, -60, 0, 20), UDim2.fromOffset(30, REEL_Y + REEL_H + 92))
	autoHint.TextColor3 = Theme.TextSoft

	local spinCost = Economy.SpinCost(pen.Zone)
	local spinText = ("Spin!  ·  %s"):format(Economy.Format(spinCost))
	local BUTTON_Y = UDim.new(1, -86)
	local spin = Theme.Button(panel, "", Theme.ButtonGreen, UDim2.fromOffset(330, 66), UDim2.new(UDim.new(0, 30), BUTTON_Y))
	Theme.CoinText(spin, spinText)

	-- Your coins, on a pill across the panel's bottom edge (Cam, 22 Dec): the pop-up covers
	-- the HUD, and on a phone you need to see what you've got left while rolling.
	local wallet = Instance.new("Frame")
	wallet.Name = "Wallet"
	wallet.AnchorPoint = Vector2.new(0.5, 0.5)
	wallet.Position = UDim2.new(0.5, 0, 1, 2)
	wallet.Size = UDim2.fromOffset(0, 34)
	wallet.AutomaticSize = Enum.AutomaticSize.X
	wallet.BackgroundColor3 = Theme.Panel
	wallet.ZIndex = 6
	wallet.Parent = panel
	Theme.Round(wallet, 999)
	Theme.Stroke(wallet, 3)
	Theme.Pad(wallet, 4, 16, 4, 10)
	local walletLayout = Instance.new("UIListLayout")
	walletLayout.FillDirection = Enum.FillDirection.Horizontal
	walletLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	walletLayout.Padding = UDim.new(0, 8)
	walletLayout.SortOrder = Enum.SortOrder.LayoutOrder
	walletLayout.Parent = wallet
	local walletCoin = Theme.CoinIcon(wallet, 24)
	walletCoin.ZIndex = 7
	local walletText = Theme.Label(wallet, "", UDim2.fromOffset(0, 26), UDim2.new())
	walletText.AutomaticSize = Enum.AutomaticSize.X
	walletText.TextSize = 22
	walletText.TextScaled = false
	walletText.LayoutOrder = 2
	walletText.ZIndex = 7
	local function showWallet()
		local coins = player:GetAttribute("Coins")
		walletText.Text = Economy.Format(if type(coins) == "number" then coins else 0)
	end
	showWallet()
	local walletConn = player:GetAttributeChangedSignal("Coins"):Connect(showWallet)
	popup.Gui.Destroying:Connect(function()
		walletConn:Disconnect()
	end)

	-- Luck: stars for this zone's level; opens the luck menu.
	local close = Theme.Button(panel, "", Theme.Sun, UDim2.fromOffset(210, 66), UDim2.new(UDim.new(1, -240), BUTTON_Y))
	Theme.CoinText(close, "Luck", true)
	local luckRow = close:FindFirstChild("CoinText") :: Frame
	local luckStars, setLuckStars = Theme.Stars(luckRow, 22, Luck.MaxLevel)
	luckStars.LayoutOrder = 3
	local function luckText()
		setLuckStars(LuckMenu.Level(pen.Zone))
	end
	luckText()
	local function luckChanged()
		weights = Luck.Weights(luckLevel())
		luckText()
		if odds:FindFirstChildWhichIsA("TextLabel") and not odds:FindFirstChild("AutoLabel") then
			oddsChips()
		end
	end
	local luckConn = player:GetAttributeChangedSignal(Luck.Attribute(pen.Zone)):Connect(luckChanged)
	local luckyConn = player:GetAttributeChangedSignal("LuckyRolls"):Connect(luckChanged)
	local boostConn = player:GetAttributeChangedSignal("LuckBoostUntil"):Connect(luckChanged)
	-- The gift's lucky boost runs out by the clock, so keep the odds true while this is open.
	task.spawn(function()
		local last = luckLevel()
		while popup.Gui.Parent do
			local now = luckLevel()
			if now ~= last then
				last = now
				luckChanged()
			end
			task.wait(0.5)
		end
	end)
	popup.Gui.Destroying:Connect(function()
		luckConn:Disconnect()
		luckyConn:Disconnect()
		boostConn:Disconnect()
	end)

	-- The reel is a row of identical crates (Cam, 23 Dec: you only find out what you've got when
	-- it opens). It also shows the animals living here when a full enclosure needs a choice.
	local cards: { Card } = {}
	local function centreOn(index: number): number
		return REEL_W / 2 - ((index - 1) * SPACING + CARD_W / 2)
	end
	local function clearStrip(count: number)
		strip:ClearAllChildren()
		table.clear(cards)
		strip.Size = UDim2.new(0, count * SPACING, 1, 0)
	end
	local function crateAt(index: number): Card
		return cards[index % CRATES + 1]
	end
	-- Puts the crates round the one in the middle.
	local function gatherRound(middle: number)
		for index = middle - CRATES // 2, middle + CRATES // 2 do
			crateAt(index).Frame.Position = UDim2.new(0, (index - 1) * SPACING + CARD_W / 2, 0.5, 0)
		end
	end
	local function showCrates()
		if #cards ~= CRATES then
			clearStrip(WIN_INDEX + CRATES)
			for i = 1, CRATES do
				cards[i] = makeCard(strip, nil, i)
			end
		end
		for _, card in cards do
			card.Frame.Visible = true
		end
		gatherRound(START_INDEX)
		strip.Position = UDim2.fromOffset(centreOn(START_INDEX), 0)
	end
	local function showAnimals(list: { AnimalCatalog.Animal })
		clearStrip(#list)
		for i, a in list do
			cards[i] = makeCard(strip, a, i)
		end
		strip.Position = UDim2.fromOffset(centreOn((#list + 1) / 2), 0)
	end
	showCrates()


	-- However it's closed (the X, Collect...): a won animal moves in, and a new animal the
	-- player didn't make room for is released.
	popup.Gui.Destroying:Connect(function()
		if state == "Won" then
			state = "Closed"
			collectRemote:FireServer(plot)
		elseif state == "Choosing" then
			state = "Closed"
			task.spawn(function()
				chooseRemote:InvokeServer(plot, "Sell")
			end)
		end
	end)

	local byId: { [string]: AnimalCatalog.Animal } = {}
	for _, a in pool do
		byId[a.Id] = a
	end

	-- An "Always release" switch for the rarity just won, so a full enclosure doesn't ask
	-- every time (the odds chips before a spin switch any rarity).
	local function autoSellRow(rarity: string)
		for _, child in odds:GetChildren() do
			if child ~= oddsLayout then
				child:Destroy()
			end
		end
		odds.Size = UDim2.new(1, -40, 0, 44)
		autoHint.Visible = false
		local current = string.split(tostring(player:GetAttribute("AutoSell_" .. plot) or ""), ",")
		local on = table.find(current, rarity) ~= nil
		local toggle = Theme.Button(odds, "", Theme.ButtonCream, UDim2.fromOffset(330, 44), UDim2.new())
		toggle.Name = "AutoLabel"
		toggle.TextSize = 18
		local function paint()
			toggle.Text = (if on then "✓  " else "") .. ("Always release %s animals here"):format(rarity)
			toggle.BackgroundColor3 = if on then Theme.Rarity[rarity] or Theme.ButtonGreen else Theme.ButtonCream
		end
		paint()
		toggle.Activated:Connect(function()
			on = not on
			paint()
			task.spawn(function()
				chooseRemote:InvokeServer(plot, "AutoSell", rarity, on)
			end)
		end)
	end

	-- The enclosure is full: show who lives there and let the player choose.
	local function showChoice(won: { [string]: any })
		state = "Choosing"
		local residents: { AnimalCatalog.Animal } = {}
		for _, id in won.Residents or {} do
			local a = byId[id]
			if a then
				table.insert(residents, a)
			end
		end
		showAnimals(residents)
		result.Text = ("Full up! Swap one out for your %s, or release it."):format(won.Name)
		result.TextColor3 = Theme.Text
		autoSellRow(won.Rarity)

		local chosen: string? = nil
		Theme.CoinText(spin, "Tap one to swap out", true)
		spin.BackgroundColor3 = Theme.ButtonCream
		spin.Position = UDim2.new(UDim.new(0, 30), BUTTON_Y)
		luckStars.Visible = false
		Theme.CoinText(close, ("Release for %s"):format(Economy.Format(won.SellValue or 0)))
		close.BackgroundColor3 = Theme.Sun
		close.Visible = true
		for i, card in cards do
			local tap = Instance.new("TextButton")
			tap.BackgroundTransparency = 1
			tap.Text = ""
			tap.Size = UDim2.fromScale(1, 1)
			tap.ZIndex = 5
			tap.Parent = card.Frame
			tap.Activated:Connect(function()
				if state ~= "Choosing" then
					return
				end
				chosen = residents[i].Id
				for j, other in cards do
					local stroke = other.Frame:FindFirstChildOfClass("UIStroke")
					if stroke then
						stroke.Color = if j == i then Theme.Berry else Theme.PanelStroke
						stroke.Thickness = if j == i then 5 else 3
					end
					other.Scale.Scale = if j == i then 1.08 else 1
				end
				Theme.CoinText(spin, ("Set %s free"):format(residents[i].Name), true)
				spin.BackgroundColor3 = Theme.ButtonGreen
			end)
		end

		spin.Activated:Connect(function()
			if state ~= "Choosing" or not chosen then
				return
			end
			state = "Busy"
			local ok, err = chooseRemote:InvokeServer(plot, "Keep", chosen)
			if not ok then
				Popup.Toast(err or "Couldn't swap.")
				state = "Choosing"
				return
			end
			popup:Close()
		end)
		close.Activated:Connect(function()
			if state ~= "Choosing" then
				return
			end
			state = "Busy"
			chooseRemote:InvokeServer(plot, "Sell")
			popup:Close()
		end)
	end
	close.Activated:Connect(function()
		if state == "Ready" then
			LuckMenu.Open(plot, pen.Id)
		end
	end)

	-- Back to the start, ready for another spin (after an auto-release).
	function backToReady()
		state = "Ready"
		oddsButton.Visible = true
		result.Text = "Who's moving in?"
		result.TextColor3 = Theme.Text
		showCrates()
		Theme.CoinText(spin, spinText)
		spin.BackgroundColor3 = Theme.ButtonGreen
		spin.Position = UDim2.new(UDim.new(0, 30), BUTTON_Y)
		Theme.CoinText(close, "Luck", true)
		close.BackgroundColor3 = Theme.Sun
		close.Visible = true
		luckStars.Visible = true
		luckText()
	end

	-- The crate at the pointer flies out and opens (GachaReveal), then we carry straight on.
	local function reveal(won: { [string]: any })
		if not popup.Gui.Parent then
			return -- closed while it was spinning
		end
		if not won.Full and not won.Sold then
			state = "Won" -- however this is closed from here, it moves in
		end
		local finished = GachaReveal.Play(popup.Gui, {
			Id = won.Id,
			Name = won.Name,
			Rarity = won.Rarity,
			New = won.New,
			From = crateAt(WIN_INDEX).Frame,
			Quick = auto,
			AutoClose = (auto and not won.Full) or won.Sold ~= nil,
			Note = if won.Sold then ("Released  ·  +%s coins"):format(Economy.Format(won.Sold :: number)) else nil,
			Hint = ("%s to %s"):format(Theme.Verb(), if won.Full then "choose who stays" else "move them in!"),
		})
		if not finished then
			return
		end
		if won.Full then
			if auto then
				setAuto(false)
				Popup.Toast("Auto-roll paused: this enclosure is full. Choose who stays, or tick a rarity to always release.")
			end
			showChoice(won)
		elseif won.Sold then
			-- Auto-released (Cam, 16 Dec): straight back to the gacha, ready for another spin.
			backToReady()
			autoNext()
		elseif auto then
			-- Auto-roll: the new animal moves straight in, then the next spin.
			collectRemote:FireServer(plot)
			backToReady()
			autoNext()
		else
			popup:Close() -- which moves it in
		end
	end

	local function startSpin()
		state = "Spinning"
		Theme.CoinText(spin, "Spinning...", true)
		local ok, won = spinRemote:InvokeServer(plot, auto)
		if not ok then
			if auto then
				setAuto(false)
			end
			Popup.Toast(won or "Couldn't spin.")
			state = "Ready"
			Theme.CoinText(spin, spinText)
			return
		end
		ModelView.Load({ won.Id }) -- another try, if it failed when the menu opened
		close.Visible = false
		spin.Position = UDim2.new(UDim.new(0.5, -165), BUTTON_Y)
		oddsButton.Visible = false
		result.Text = "..."
		result.TextColor3 = Theme.Text


		local startX = centreOn(START_INDEX)
		-- Land a little off-centre, then nudge into place like a real reel.
		local landX = centreOn(WIN_INDEX) + (math.random() - 0.5) * CARD_W * 0.5
		local finalX = centreOn(WIN_INDEX)
		local duration = Config.Gacha.SpinSeconds * (if auto then 0.55 else 1)
		local started = os.clock()
		local lastIndex = START_INDEX
		strip.Position = UDim2.fromOffset(startX, 0)
		while true do
			local t = math.min(1, (os.clock() - started) / duration)
			local x = startX + (landX - startX) * easeOutQuart(t)
			strip.Position = UDim2.fromOffset(x, 0)
			-- Click each time a new card passes the pointer, and give it a little bump.
			local index = math.floor((REEL_W / 2 - x) / SPACING) + 1
			if index ~= lastIndex then
				lastIndex = index
				Sounds.Tick(index)
				gatherRound(index)
				local card = crateAt(index)
				card.Scale.Scale = 1.08
				TweenService:Create(card.Scale, TweenInfo.new(0.15), { Scale = 1 }):Play()
				for _, kick in pointers do
					kick.Scale = 1.35
					TweenService:Create(kick, TweenInfo.new(0.12), { Scale = 1 }):Play()
				end
			end
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		TweenService:Create(strip, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(finalX, 0),
		}):Play()
		task.wait(0.4)
		reveal(won)
	end

	spin.Activated:Connect(function()
		if state == "Ready" then
			local coins = player:GetAttribute("Coins")
			if type(coins) == "number" and coins < spinCost then
				Popup.Toast(("You need %s coins to spin. Visitors pay you as they look round!"):format(Economy.Format(spinCost)))
				return
			end
			task.spawn(startSpin)
		end
	end)

	-- Auto-roll (Robux game pass, Cam 16 Dec): a toggle at the top. On, it spins again and
	-- again: new animals move straight in, ticked rarities are released, and it pauses when
	-- the enclosure is full (you choose who stays), or when coins run out.
	local autoButton = Theme.Button(panel, "🔁 Auto", Theme.Lilac, UDim2.fromOffset(130, 40), UDim2.new(1, if #fromHouse > 0 then -402 else -162, 0, 20))
	autoButton.ZIndex = 4
	Theme.Pad(autoButton, 7, 12, 10, 12) -- bigger words than the usual padding leaves room for
	if #fromHouse > 0 then
		sub.Size = UDim2.new(1, -440, 0, 24)
	else
		sub.Size = UDim2.new(1, -200, 0, 24)
	end
	function setAuto(on: boolean)
		auto = on
		autoButton.Text = if on then "⏸ Stop" else "🔁 Auto"
		autoButton.BackgroundColor3 = if on then Theme.Peach else Theme.Lilac
	end
	function autoNext()
		if not auto or state ~= "Ready" or not popup.Gui.Parent then
			return
		end
		local coins = player:GetAttribute("Coins")
		if type(coins) == "number" and coins < spinCost then
			setAuto(false)
			Popup.Toast("Auto-roll stopped: not enough coins for another spin.")
			return
		end
		task.spawn(startSpin)
	end
	autoButton.Activated:Connect(function()
		if player:GetAttribute("Pass_AutoRoll") ~= true then
			GachaMenu.OfferAutoRoll()
			return
		end
		setAuto(not auto)
		autoNext()
	end)
end

-- The Auto-roll game pass offer: what it does, and a Robux button.
function GachaMenu.OfferAutoRoll()
	local player = Players.LocalPlayer
	if player.PlayerGui:FindFirstChild("AutoRollOffer") then
		return
	end
	local pass = Config.GamePasses.AutoRoll
	local popup = Popup.Open("AutoRollOffer", 440, 330, { Title = "Auto-roll", TitleColor = Theme.Lilac })
	popup.Gui.DisplayOrder = 12
	local panel = popup.Panel
	local body = Theme.Body(
		panel,
		"Let the gacha spin by itself! New animals move straight in, rarities you've ticked are released, and it stops when the enclosure's full or your coins run out.",
		18,
		UDim2.new(1, -60, 0, 130),
		UDim2.fromOffset(30, 44)
	)
	body.TextWrapped = true
	local note = Theme.Body(panel, "Works in every enclosure, forever.", 16, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 180))
	note.TextColor3 = Theme.TextSoft
	local buy = Theme.Button(panel, ("Get it  ·  R$ %d"):format(pass.Price), Theme.ButtonGreen, UDim2.fromOffset(260, 60), UDim2.new(0.5, -130, 1, -84))
	buy.Activated:Connect(function()
		if pass.Id == 0 then
			Popup.Toast("Auto-roll isn't in the shop yet. Coming soon!")
			return
		end
		MarketplaceService:PromptGamePassPurchase(player, pass.Id)
		popup:Close()
	end)
end

-- The Animal House's animals that can move into this enclosure: tap one to bring it back.
function GachaMenu.OpenHouse(plot: number, list: { { Index: number, Animal: AnimalCatalog.Animal } }, onMoved: () -> ())
	local upgrades = remotes:WaitForChild("Upgrades") :: RemoteFunction
	local width = math.max(420, math.min(#list, 4) * (CARD_W + 12) + 60)
	local popup = Popup.Open("AnimalHouse", width, 300, { Title = "Animal House", TitleColor = Theme.Sky })
	popup.Gui.DisplayOrder = 12
	local panel = popup.Panel
	local sub = Theme.Body(panel, "Tap an animal to bring it back to this enclosure.", 17, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 30))
	sub.TextXAlignment = Enum.TextXAlignment.Left
	local row = Instance.new("ScrollingFrame")
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Position = UDim2.fromOffset(20, 66)
	row.Size = UDim2.new(1, -40, 0, CARD_H + 30)
	row.ScrollingDirection = Enum.ScrollingDirection.X
	row.AutomaticCanvasSize = Enum.AutomaticSize.X
	row.CanvasSize = UDim2.new()
	row.ScrollBarThickness = 10
	row.ScrollBarImageColor3 = Theme.TextSoft
	row.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 12)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	Theme.Pad(row, 6, 6, 6, 6)
	local busy = false
	for i, entry in list do
		local card = makeCard(row, entry.Animal, i)
		card.Frame.AnchorPoint = Vector2.new(0, 0)
		card.Frame.LayoutOrder = i
		local tap = Instance.new("TextButton")
		tap.BackgroundTransparency = 1
		tap.Text = ""
		tap.Size = UDim2.fromScale(1, 1)
		tap.ZIndex = 5
		tap.Parent = card.Frame
		tap.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, err = upgrades:InvokeServer("FromHouse", plot, entry.Index)
			if ok then
				popup:Close()
				onMoved()
			else
				Popup.Toast(err or "Couldn't move it.")
				busy = false
			end
		end)
	end
end

return GachaMenu
