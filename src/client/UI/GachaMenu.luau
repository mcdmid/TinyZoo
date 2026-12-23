--!strict
-- The animal gacha: a slot-machine reel of silhouetted animals from the enclosure's zone.
-- Press Spin, the reel whizzes past, slows down and lands on the animal you've won, which
-- then lights up in full colour. Rare and better go past as mystery crates, and landing on one
-- plays the big crate reveal (GachaReveal). Collect sends it bouncing into the enclosure.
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
local Sounds = require(script.Parent:WaitForChild("Sounds"))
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
local STRIP_LENGTH = 42
local WIN_INDEX = 36 -- the winner's place on the strip


-- Weighted pick for the decoy cards, using the real odds.
local function randomAnimal(pool: { AnimalCatalog.Animal }, weights: { [string]: number }): AnimalCatalog.Animal
	local total = 0
	for _, a in pool do
		total += weights[a.Rarity] or 0
	end
	local pick = math.random() * total
	for _, a in pool do
		pick -= weights[a.Rarity] or 0
		if pick <= 0 then
			return a
		end
	end
	return pool[#pool]
end

type Card = { Frame: Frame, View: ViewportFrame?, Scale: UIScale }

-- mystery: a crate instead of the animal, so nobody knows which rare one it is until it opens.
local function makeCard(parent: Instance, animal: AnimalCatalog.Animal, index: number, mystery: boolean?): Card
	local frame = Instance.new("Frame")
	frame.Name = "Card" .. index
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(CARD_W, CARD_H)
	frame.Position = UDim2.new(0, (index - 1) * SPACING + CARD_W / 2, 0.5, 0)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Parent = parent
	Theme.Round(frame, 18)
	Theme.Stroke(frame, 3, Theme.PanelStroke)
	-- A strip of rarity colour along the bottom, so a gold one flashing past gets a gasp.
	local stripe = Instance.new("Frame")
	stripe.Name = "Rarity"
	stripe.BackgroundColor3 = if mystery then Color3.new(1, 1, 1) else Theme.Rarity[animal.Rarity] or Theme.PanelStroke
	stripe.AnchorPoint = Vector2.new(0.5, 1)
	stripe.Position = UDim2.new(0.5, 0, 1, -6)
	stripe.Size = UDim2.new(1, -20, 0, 10)
	stripe.Parent = frame
	Theme.Round(stripe, 999)
	if mystery then
		-- All three colours it could turn out to be.
		local mix = Instance.new("UIGradient")
		mix.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Rarity.Rare),
			ColorSequenceKeypoint.new(0.5, Theme.Rarity.Epic),
			ColorSequenceKeypoint.new(1, Theme.Rarity.Legendary),
		})
		mix.Parent = stripe
		frame.BackgroundColor3 = Color3.fromRGB(255, 244, 206)
	end
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(6, 6)
	holder.Size = UDim2.new(1, -12, 1, -24)
	holder.Parent = frame
	local view: ViewportFrame? = nil
	if mystery then
		GachaReveal.CrateIcon(holder)
	else
		local v = ModelView.Animal(holder, animal.Id)
		v.ImageColor3 = Theme.Silhouette
		view = v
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

	-- This zone's odds at the player's luck level (the Luck button below), plus the daily
	-- gift's extra luck while this enclosure has lucky spins left.
	local function luckLevel(): number
		local rolls = player:GetAttribute("LuckyRolls")
		local boostUntil = player:GetAttribute("LuckBoostUntil")
		local lucky = (player:GetAttribute("LuckyPlot") == plot and type(rolls) == "number" and rolls > 0)
			or (type(boostUntil) == "number" and boostUntil > os.time())
		return LuckMenu.Level(pen.Zone) + (if lucky then Config.DailyGift.LuckBonus else 0)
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

	-- Sun rays behind the winning card (hidden until the reveal).
	local rays = Instance.new("Frame")
	rays.Name = "Rays"
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.5)
	rays.Size = UDim2.fromOffset(1, 1)
	rays.BackgroundTransparency = 1
	rays.Visible = false
	rays.Parent = window
	for i = 1, 6 do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Size = UDim2.fromOffset(34, 420)
		bar.Rotation = i * 30
		bar.BackgroundColor3 = Color3.new(1, 1, 1)
		bar.BackgroundTransparency = 0.55
		bar.BorderSizePixel = 0
		bar.Parent = rays
	end

	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(0, STRIP_LENGTH * SPACING, 1, 0)
	strip.ZIndex = 2
	strip.Parent = window

	local spinRays = RunService.RenderStepped:Connect(function(dt)
		if rays.Visible then
			rays.Rotation += dt * 40
		end
	end)
	popup.Gui.Destroying:Connect(function()
		spinRays:Disconnect()
	end)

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

	local result = Theme.Label(panel, "Spin to find out who's moving in!", UDim2.new(1, -60, 0, 36), UDim2.fromOffset(30, REEL_Y + REEL_H + 14))
	Theme.MaxText(result, 30)

	local state = "Ready" -- Ready, Spinning, Won, Choosing, Released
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
	popup.Gui.Destroying:Connect(function()
		luckConn:Disconnect()
		luckyConn:Disconnect()
		boostConn:Disconnect()
	end)

	-- Fill the reel. Before a spin it shows every animal in the zone once.
	local cards: { Card } = {}
	local function fill(list: { AnimalCatalog.Animal }, mysteries: boolean?)
		strip:ClearAllChildren()
		table.clear(cards)
		strip.Size = UDim2.new(0, #list * SPACING, 1, 0)
		for i, a in list do
			cards[i] = makeCard(strip, a, i, mysteries == true and GachaReveal.IsBig(a.Rarity))
		end
	end
	local function centreOn(index: number): number
		return REEL_W / 2 - ((index - 1) * SPACING + CARD_W / 2)
	end
	fill(pool)
	strip.Position = UDim2.fromOffset(centreOn(math.ceil(#pool / 2)), 0)

	local function finish()
		popup:Close()
	end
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
	local function showChoice(won: { [string]: any }, straightAway: boolean)
		state = "Choosing"
		if not straightAway then
			task.wait(1.4)
		end
		if state ~= "Choosing" then
			return
		end
		rays.Visible = false
		local residents: { AnimalCatalog.Animal } = {}
		for _, id in won.Residents or {} do
			local a = byId[id]
			if a then
				table.insert(residents, a)
			end
		end
		fill(residents)
		strip.Position = UDim2.fromOffset(centreOn((#residents + 1) / 2), 0)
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
			if card.View then
				card.View.ImageColor3 = Color3.new(1, 1, 1)
			end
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
		rays.Visible = false
		result.Text = "Spin to find out who's moving in!"
		result.TextColor3 = Theme.Text
		fill(pool)
		strip.Position = UDim2.fromOffset(centreOn(math.ceil(#pool / 2)), 0)
		Theme.CoinText(spin, spinText)
		spin.BackgroundColor3 = Theme.ButtonGreen
		spin.Position = UDim2.new(UDim.new(0, 30), BUTTON_Y)
		Theme.CoinText(close, "Luck", true)
		close.BackgroundColor3 = Theme.Sun
		close.Visible = true
		luckStars.Visible = true
		luckText()
	end

	-- Lights up the winning card on the reel, and names it underneath.
	local function lightUp(card: Card, won: { [string]: any })
		local colour = Theme.Rarity[won.Rarity] or Theme.Accent
		for _, other in cards do
			if other ~= card then
				TweenService:Create(other.Frame, TweenInfo.new(0.3), { BackgroundTransparency = 0.5 }):Play()
				if other.View then
					TweenService:Create(other.View, TweenInfo.new(0.3), { ImageTransparency = 0.6 }):Play()
				end
			end
		end
		rays.Visible = true
		for _, bar in rays:GetChildren() do
			(bar :: Frame).BackgroundColor3 = colour
		end
		card.Frame.ZIndex = 2
		TweenService:Create(card.Scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.12 }):Play()
		if card.View then
			TweenService:Create(card.View, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { ImageColor3 = Color3.new(1, 1, 1) }):Play()
		end
		if won.New then
			local tag = Theme.Chip(card.Frame, "NEW!", Theme.Berry, 15)
			tag.TextColor3 = Color3.new(1, 1, 1)
			tag.AnchorPoint = Vector2.new(0.5, 0)
			tag.Position = UDim2.new(1, -20, 0, 4)
			tag.Rotation = 10
			tag.ZIndex = 4
		end
		TweenService:Create(card.Frame, TweenInfo.new(0.4), { BackgroundColor3 = colour:Lerp(Color3.new(1, 1, 1), 0.55) }):Play()

		result.Text = ("%s!  %s"):format(string.upper(won.Rarity), won.Name)
		result.TextColor3 = colour:Lerp(Theme.Text, 0.35)
		local grow = Instance.new("UIScale")
		grow.Scale = 0.4
		grow.Parent = result
		TweenService:Create(grow, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end

	local function reveal(won: { [string]: any })
		if not popup.Gui.Parent then
			return -- closed while it was spinning
		end
		local big = GachaReveal.IsBig(won.Rarity)
		if big then
			if not won.Full and not won.Sold then
				state = "Won" -- however this is closed from here, it moves in
			end
			local finished = GachaReveal.Play(popup.Gui, {
				Id = won.Id,
				Name = won.Name,
				Rarity = won.Rarity,
				New = won.New,
				From = cards[WIN_INDEX].Frame,
				Quick = auto,
				AutoClose = (auto and not won.Full) or won.Sold ~= nil,
				Note = if won.Sold then ("Released  ·  +%s coins"):format(Economy.Format(won.Sold :: number)) else nil,
				Hint = ("%s to %s"):format(Theme.Verb(), if won.Full then "choose who stays" else "move them in!"),
				OnDark = function()
					-- Behind the dark, the crate on the reel becomes the animal that was in it.
					cards[WIN_INDEX].Frame:Destroy()
					cards[WIN_INDEX] = makeCard(strip, byId[won.Id], WIN_INDEX)
					lightUp(cards[WIN_INDEX], won)
				end,
			})
			if not finished then
				return
			end
		else
			Sounds.Reveal(won.Rarity)
			lightUp(cards[WIN_INDEX], won)
			GachaReveal.Pop(panel, Vector2.new(WIDTH / 2, REEL_Y + REEL_H / 2), won.Rarity)
		end

		if won.Full then
			if auto then
				setAuto(false)
				Popup.Toast("Auto-roll paused: this enclosure is full. Choose who stays, or tick a rarity to always release.")
			end
			showChoice(won, big)
			return
		end
		if big then
			-- The crate reveal has already shown it off, so carry straight on.
			if won.Sold then
				backToReady()
				autoNext()
			elseif auto then
				collectRemote:FireServer(plot)
				backToReady()
				autoNext()
			else
				finish()
			end
			return
		end
		if won.Sold then
			-- Auto-released (Cam, 16 Dec): show it for a moment, then straight back to the
			-- gacha, ready for another spin.
			state = "Released"
			Theme.CoinText(spin, ("Released  ·  +%s"):format(Economy.Format(won.Sold :: number)))
			spin.BackgroundColor3 = Theme.Sun
			spin.Position = UDim2.new(UDim.new(0.5, -165), BUTTON_Y)
			close.Visible = false
			task.wait(if auto then 0.8 else 1.3)
			if state == "Released" and popup.Gui.Parent then
				backToReady()
				autoNext()
			end
			return
		end
		if auto then
			-- Auto-roll: the new animal moves straight in, then the next spin.
			state = "Won"
			Theme.CoinText(spin, "Moving in!", true)
			spin.BackgroundColor3 = Theme.Sun
			task.wait(0.9)
			if state == "Won" and auto and popup.Gui.Parent then
				collectRemote:FireServer(plot)
				backToReady()
				autoNext()
				return
			end
			if state ~= "Won" then
				return
			end
		end
		state = "Won"
		do
			Theme.CoinText(spin, "Collect!", true)
		end
		spin.BackgroundColor3 = Theme.Sun
		spin.Position = UDim2.new(UDim.new(0.5, -165), BUTTON_Y)
		close.Visible = false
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
		close.Visible = false
		spin.Position = UDim2.new(UDim.new(0.5, -165), BUTTON_Y)
		result.Text = "..."
		result.TextColor3 = Theme.Text

		-- A fresh strip of random decoys with the winner at WIN_INDEX.
		local list = {}
		for i = 1, STRIP_LENGTH do
			list[i] = randomAnimal(pool, weights)
		end
		for _, a in pool do
			if a.Id == won.Id then
				list[WIN_INDEX] = a
			end
		end
		fill(list, true)

		local startX = centreOn(3)
		-- Land a little off-centre, then nudge into place like a real reel.
		local landX = centreOn(WIN_INDEX) + (math.random() - 0.5) * CARD_W * 0.5
		local finalX = centreOn(WIN_INDEX)
		local duration = Config.Gacha.SpinSeconds * (if auto then 0.55 else 1)
		local started = os.clock()
		local lastIndex = 0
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
				local card = cards[index]
				if card then
					card.Scale.Scale = 1.08
					TweenService:Create(card.Scale, TweenInfo.new(0.15), { Scale = 1 }):Play()
				end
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
		elseif state == "Won" then
			finish()
		end
	end)

	-- Auto-roll (Robux game pass, Cam 16 Dec): a toggle at the top. On, it spins again and
	-- again: new animals move straight in, ticked rarities are released, and it pauses when
	-- the enclosure is full (you choose who stays), or when coins run out.
	local autoButton = Theme.Button(panel, "🔁 Auto", Theme.ButtonCream, UDim2.fromOffset(130, 40), UDim2.new(1, if #fromHouse > 0 then -402 else -162, 0, 20))
	autoButton.ZIndex = 4
	autoButton.TextSize = 20
	if #fromHouse > 0 then
		sub.Size = UDim2.new(1, -440, 0, 24)
	else
		sub.Size = UDim2.new(1, -200, 0, 24)
	end
	function setAuto(on: boolean)
		auto = on
		autoButton.Text = if on then "⏸ Stop" else "🔁 Auto"
		autoButton.BackgroundColor3 = if on then Theme.Lilac else Theme.ButtonCream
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
		if card.View then
			card.View.ImageColor3 = Color3.new(1, 1, 1)
		end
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
