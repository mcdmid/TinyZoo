--!strict
-- Travel (Cam, 16 Dec): walk up to an airplane (your car park, or the middle of Zoo Island)
-- and tap it to open this menu.
--   * At your zoo: fly to Zoo Island, fly to a zoo code, your own code and likes, and the
--     📷 billboard photo.
--   * Visiting a zoo: like it, fly home, Zoo Island or another code.
--   * On Zoo Island: fly home or to a code (the billboards fly you to their zoos).
-- While visiting or on the island a small chip at the top says where you are, with a
-- 🥉 reminder while your bronze token for this zoo is unspent. Server: VisitService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local HudLayout = require(script.Parent:WaitForChild("HudLayout"))

local TravelMenu = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = remotes:WaitForChild("Visit") :: RemoteFunction
local busy = false
local tokenLeft = false

type Info = {
	Mode: string,
	Code: string,
	Host: string?,
	HostCode: string?,
	Away: boolean?, -- a tour: the keeper is offline
	Token: boolean,
	Liked: boolean,
	Likes: number,
	Studio: boolean,
	Gate: string?,
}

local function call(action: string, arg: any?): (boolean, any)
	if busy then
		return false, nil
	end
	busy = true
	local ok, a, b = pcall(function()
		return remote:InvokeServer(action, arg)
	end)
	busy = false
	if not ok then
		return false, "Couldn't reach the server."
	end
	return a, b
end

local function codeBox(parent: Instance, y: number, onGo: (string) -> ())
	local box = Instance.new("TextBox")
	box.Name = "CodeBox"
	box.Position = UDim2.fromOffset(40, y)
	box.Size = UDim2.new(1, -230, 0, 60)
	box.BackgroundColor3 = Theme.Card
	box.Font = Theme.Font
	box.TextSize = 30
	box.TextColor3 = Theme.Text
	box.PlaceholderText = "Zoo code"
	box.PlaceholderColor3 = Theme.TextSoft
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Parent = parent
	Theme.Round(box, 999)
	Theme.Stroke(box, 3)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local clean = string.upper((string.gsub(box.Text, "[^%w]", "")))
		clean = string.sub(clean, 1, Config.Visiting.CodeLength)
		if clean ~= box.Text then
			box.Text = clean
		end
	end)
	local go = Theme.Button(parent, "Fly ✈", Theme.Leaf, UDim2.fromOffset(160, 60), UDim2.new(1, -180, 0, y))
	go.Activated:Connect(function()
		onGo(box.Text)
	end)
end

-- Photo mode ------------------------------------------------------------------------------------

-- Hides the HUD, shows a viewfinder; Snap saves the camera as the zoo's billboard photo.
local function photoMode()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local hidden: { ScreenGui } = {}
	for _, gui in playerGui:GetChildren() do
		if gui:IsA("ScreenGui") and gui.Enabled then
			gui.Enabled = false
			table.insert(hidden, gui)
		end
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "PhotoMode"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 30
	gui.Parent = playerGui
	-- Viewfinder: the billboard's shape (16 x 10) in the middle, corners marked.
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.47)
	frame.Size = UDim2.fromScale(0.7, 0.7)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1.6
	aspect.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 4
	stroke.Transparency = 0.2
	stroke.Parent = frame
	Theme.Round(frame, 24)
	local hint = Theme.Chip(gui, "Move the camera to frame your zoo, then Snap!", Theme.Sun, 18)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0, 24)
	local snap = Theme.Button(gui, "📷 Snap", Theme.Leaf, UDim2.fromOffset(200, 70), UDim2.new(0.5, -210, 1, -100))
	local cancel = Theme.Button(gui, "Cancel", Theme.ButtonCream, UDim2.fromOffset(200, 70), UDim2.new(0.5, 10, 1, -100))
	local function close()
		gui:Destroy()
		for _, g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
	end
	cancel.Activated:Connect(close)
	snap.Activated:Connect(function()
		local cam = Workspace.CurrentCamera
		local cf = cam.CFrame
		local look = cf.LookVector
		-- A quick white flash, like a camera.
		local flash = Instance.new("Frame")
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = Color3.new(1, 1, 1)
		flash.Parent = gui
		local t0 = os.clock()
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			local k = (os.clock() - t0) / 0.35
			flash.BackgroundTransparency = math.min(1, k)
			if k >= 1 then
				conn:Disconnect()
			end
		end)
		local ok, msg = call("Photo", { cf.X, cf.Y, cf.Z, look.X, look.Y, look.Z })
		task.wait(0.4)
		close()
		Popup.Toast(if type(msg) == "string" then msg elseif ok then "Snap! 📷" else "Couldn't save the photo.")
	end)
end

-- Friends' zoos ---------------------------------------------------------------------------------

-- A list of your Roblox friends who have a zoo: 🟢 playing now, 💤 away (look round on a
-- tour). Tap Fly to go. Zoos with a closed or friends-only gate say so on their row.
local function friendsMenu(onFly: (number) -> ())
	local popup = Popup.Open("FriendZoos", 560, 500, { Title = "Friends' zoos 👫", TitleColor = Theme.Leaf })
	local panel = popup.Panel
	local status = Theme.Body(panel, "Looking for your friends...", 18, UDim2.new(1, -80, 0, 30), UDim2.fromOffset(40, 50))
	local ok, rows = call("Friends")
	if not panel.Parent then
		return
	end
	if not ok or type(rows) ~= "table" or #rows == 0 then
		status.Text = if ok then "None of your friends has a zoo yet. Share your zoo code with them!" else "Couldn't find your friends just now."
		status.TextWrapped = true
		status.Size = UDim2.new(1, -80, 0, 60)
		return
	end
	status.Text = ("%d friend%s with a zoo"):format(#rows, if #rows == 1 then "" else "s")
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(30, 90)
	list.Size = UDim2.new(1, -60, 1, -110)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Theme.PanelStroke
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i, row in rows do
		local card = Theme.CardFrame(list)
		card.LayoutOrder = i
		card.Size = UDim2.new(1, -12, 0, 70)
		local name = Theme.Label(card, ("%s %s"):format(if row.Open then "🟢" else "💤", tostring(row.N)), UDim2.new(1, -190, 0, 32), UDim2.fromOffset(16, 6))
		name.TextXAlignment = Enum.TextXAlignment.Left
		Theme.MaxText(name, 24)
		local note = if row.Gate == "Closed" then "🔒 Gate closed"
			elseif row.Gate == "Friends" then "👫 Friends only"
			elseif row.Open then "Playing now"
			else "Away: have a look round"
		local sub = Theme.Body(card, note, 15, UDim2.new(1, -190, 0, 22), UDim2.fromOffset(18, 40))
		sub.TextXAlignment = Enum.TextXAlignment.Left
		if row.Gate ~= "Closed" then
			local go = Theme.Button(card, "Fly ✈", Theme.Leaf, UDim2.fromOffset(140, 50), UDim2.new(1, -156, 0, 10))
			go.Activated:Connect(function()
				popup:Close()
				onFly(row.U)
			end)
		end
	end
end

-- The menu ----------------------------------------------------------------------------------------

function TravelMenu.Open()
	if Players.LocalPlayer.PlayerGui:FindFirstChild("TravelMenu") then
		return
	end
	local ok, result = call("Info")
	if not ok or type(result) ~= "table" then
		Popup.Toast(if type(result) == "string" then result else "Couldn't open travel right now.")
		return
	end
	local info = result :: Info
	local hub = info.Mode == "Hub"
	local visiting = info.Host ~= nil
	local title = if hub then "Zoo Island ✈" elseif visiting then ("%s's zoo"):format(info.Host :: string) else "Travel ✈"
	local extra = if not hub and not visiting then 150 else 76 -- friends button (+ gate row at home)
	local popup = Popup.Open("TravelMenu", 580, (if visiting then (if info.Away then 560 else 520) else 470) + extra, { Title = title, TitleColor = Theme.Sky })
	local panel = popup.Panel

	local function fly(action: string, arg: any?)
		local done, err = call(action, arg)
		if done then
			Popup.Toast("All aboard! ✈")
			popup:Close()
		elseif err then
			Popup.Toast(err)
		end
	end
	local y = 52
	local function line(text: string, size: number?)
		local label = Theme.Body(panel, text, size or 18, UDim2.new(1, -80, 0, 26), UDim2.fromOffset(40, y))
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextWrapped = true
		y += 32
		return label
	end

	if not hub and not visiting then
		-- At your own zoo.
		local island = Theme.Button(panel, "🏝️ Fly to Zoo Island", Theme.Sun, UDim2.new(1, -80, 0, 64), UDim2.fromOffset(40, y))
		island.Activated:Connect(function()
			fly("Hub")
		end)
		y += 80
		line("Fly to a friend's zoo:")
		codeBox(panel, y, function(code)
			fly("Go", code)
		end)
		y += 76
		local code = line(("Your zoo code:  %s     💛 %d likes"):format(if info.Code ~= "" then info.Code else "…", info.Likes), 22)
		code.Font = Theme.Font
		local photo = Theme.Button(panel, "📷 Billboard photo", Theme.ButtonCream, UDim2.new(1, -80, 0, 56), UDim2.fromOffset(40, y + 4))
		photo.Activated:Connect(function()
			popup:Close()
			task.wait(0.3)
			photoMode()
		end)
		y += 70
		-- The zoo gate (Cam, 17 Dec): who may fly in.
		line("Your zoo gate:")
		local gates = { { "Open", "🔓 Everyone" }, { "Friends", "👫 Friends" }, { "Closed", "🔒 Closed" } }
		local gateButtons: { TextButton } = {}
		local current = info.Gate or "Open"
		local function paintGates()
			for i, g in gates do
				gateButtons[i].BackgroundColor3 = if g[1] == current then Theme.Leaf else Theme.ButtonCream
			end
		end
		for i, g in gates do
			local b = Theme.Button(panel, g[2], Theme.ButtonCream, UDim2.new(1 / 3, -24, 0, 52), UDim2.new((i - 1) / 3, if i == 1 then 40 else 24 - (i - 2) * 8, 0, y))
			b.TextSize = 20
			gateButtons[i] = b
			b.Activated:Connect(function()
				local done, msg = call("Gate", g[1])
				if done then
					current = g[1]
					paintGates()
				end
				if msg then
					Popup.Toast(msg)
				end
			end)
		end
		paintGates()
		y += 66
		local friends = Theme.Button(panel, "👫 Friends' zoos", Theme.Leaf, UDim2.new(1, -80, 0, 56), UDim2.fromOffset(40, y))
		friends.Activated:Connect(function()
			popup:Close()
			friendsMenu(function(userId)
				fly("GoUser", userId)
			end)
		end)
		y += 70
		if info.Studio then
			line("Flying only works in the live game, not in a Studio test.", 15)
		end
	else
		if visiting then
			if info.Away then
				line(("💤 %s is away right now. Have a look round! Tokens and likes wait for them."):format(info.Host :: string), 15)
				y += 10
			end
			line(("💛 %d likes  ·  code %s"):format(info.Likes, info.HostCode or "?"))
			local like = Theme.Button(panel, "", Theme.Berry, UDim2.new(1, -80, 0, 60), UDim2.fromOffset(40, y))
			local function paintLike(liked: boolean)
				like.Text = if liked then "💛 Liked ✓" else "💛 Like this zoo"
				like.BackgroundColor3 = if liked then Theme.PanelDeep else Theme.Berry
			end
			paintLike(info.Liked)
			like.Activated:Connect(function()
				local done, msg = call("Like")
				if msg then
					Popup.Toast(msg)
				end
				if done then
					paintLike(true)
				end
			end)
			y += 72
			line(if info.Token
				then "🥉 You have a bronze token: tap any enclosure's sign to spend it (x2 coins for 10 min)."
				else "🥉 You've spent today's bronze token here. Thank you!", 16)
			y += 14
		end
		local home = Theme.Button(panel, "🏠 Fly home", Theme.Leaf, UDim2.new(if hub then 1 else 0.5, if hub then -80 else -46, 0, 60), UDim2.fromOffset(40, y))
		home.Activated:Connect(function()
			fly("Home")
		end)
		if not hub then
			local island = Theme.Button(panel, "🏝️ Zoo Island", Theme.Sun, UDim2.new(0.5, -46, 0, 60), UDim2.new(0.5, 6, 0, y))
			island.Activated:Connect(function()
				fly("Hub")
			end)
		end
		y += 76
		line("Fly to a zoo code:")
		codeBox(panel, y, function(code)
			fly("Go", code)
		end)
		y += 76
		local friends = Theme.Button(panel, "👫 Friends' zoos", Theme.Leaf, UDim2.new(1, -80, 0, 56), UDim2.fromOffset(40, y))
		friends.Activated:Connect(function()
			popup:Close()
			friendsMenu(function(userId)
				fly("GoUser", userId)
			end)
		end)
		y += 70
		if hub then
			line("Or walk up to a billboard and tap it to fly to that zoo.", 15)
		end
	end
end

-- Joining a friend ------------------------------------------------------------------------------

-- Covers the screen while someone who joined a friend is flown to their own zoo first.
local cover: ScreenGui? = nil
local function setCover(on: boolean)
	if cover then
		cover:Destroy()
		cover = nil
	end
	if not on then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "FlyingHome"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	local back = Instance.new("TextButton") -- a button so taps don't reach the zoo behind
	back.Text = ""
	back.AutoButtonColor = false
	back.BackgroundColor3 = Theme.Sky
	back.BorderSizePixel = 0
	back.Size = UDim2.fromScale(1, 1)
	back.Parent = gui
	local title = Theme.Label(back, "Flying to your zoo ✈", UDim2.new(0.9, 0, 0, 56), UDim2.fromScale(0.5, 0.44))
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	Theme.MaxText(title, 44)
	local sub = Theme.Body(back, "You can visit your friend from there.", 22, UDim2.new(0.9, 0, 0, 60), UDim2.new(0.5, 0, 0.44, 60))
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.TextColor3 = Theme.Text
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	cover = gui
	-- Never leave anyone stuck behind it.
	task.delay(45, function()
		if cover == gui then
			setCover(false)
		end
	end)
end

-- In your own car park, after joining a friend from Roblox: fly to the zoo they're in?
local function askToVisit(userId: number, friend: string, zooName: string)
	local popup = Popup.Open("VisitFriend", 520, 300, { Title = "Visit a friend? ✈", TitleColor = Theme.Sky })
	local panel = popup.Panel
	local head = Theme.Label(panel, if friend == zooName then ("%s is at their zoo!"):format(friend) else ("%s is at %s's zoo!"):format(friend, zooName),
		UDim2.new(1, -80, 0, 44), UDim2.fromOffset(40, 52))
	Theme.MaxText(head, 30)
	Theme.Body(panel, "Fly over now, or stay here and visit later from your airplane.", 20, UDim2.new(1, -80, 0, 60), UDim2.fromOffset(40, 104))
	local go = Theme.Button(panel, "Fly there ✈", Theme.Leaf, UDim2.new(0.5, -46, 0, 64), UDim2.new(0, 40, 1, -100))
	local stay = Theme.Button(panel, "Stay here", Theme.ButtonCream, UDim2.new(0.5, -46, 0, 64), UDim2.new(0.5, 6, 1, -100))
	stay.Activated:Connect(function()
		popup:Close()
	end)
	go.Activated:Connect(function()
		local done, msg = call("GoUser", userId)
		if done then
			Popup.Toast("All aboard! ✈")
			popup:Close()
		elseif msg then
			Popup.Toast(msg)
		end
	end)
end

-- Where-you-are chip ------------------------------------------------------------------------------

local function clock(seconds: number): string
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

function TravelMenu.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "TravelChip"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 2
	gui.Parent = player:WaitForChild("PlayerGui")

	local travelOpen = remotes:WaitForChild("TravelOpen") :: RemoteEvent
	travelOpen.OnClientEvent:Connect(function(what: any)
		if type(what) ~= "table" then
			TravelMenu.Open() -- they tapped an airplane
		elseif what.Cover ~= nil then
			setCover(what.Cover == true)
		elseif type(what.Ask) == "number" then
			askToVisit(what.Ask, tostring(what.Friend), tostring(what.ZooName))
		end
	end)

	-- A tappable chip at the top: opens the menu (so visitors can always get home).
	local chip = Instance.new("TextButton")
	chip.AutoButtonColor = false
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, 64)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Size = UDim2.fromOffset(0, 36)
	chip.BackgroundColor3 = Theme.Sun
	chip.FontFace = Theme.BodyFace
	chip.TextSize = 18
	chip.TextColor3 = Theme.Text
	chip.Visible = false
	chip.Parent = gui
	Theme.Round(chip, 999)
	Theme.Pad(chip, 0, 14, 0, 14)
	Theme.Squish(chip)
	chip.Activated:Connect(TravelMenu.Open)
	-- On touch it stays between the menu buttons and the right edge (it ran over the rating
	-- pill on Cam's phone), under the objective when there is one.
	HudLayout.HideWhileBuilding(gui)
	chip.TextTruncate = Enum.TextTruncate.AtEnd
	local most = Instance.new("UISizeConstraint")
	most.Parent = chip
	local function dock()
		local touch = Theme.IsTouch()
		local width = Workspace.CurrentCamera.ViewportSize.X
		local objective = player:GetAttribute("Objective")
		local below = not touch or (type(objective) == "string" and objective ~= "")
		chip.Position = UDim2.new(0.5, 0, 0, if below then 64 else 8)
		chip.TextSize = if touch then 16 else 18
		most.MaxSize = Vector2.new(if touch then math.clamp(width - 2 * (HudLayout.CornerSize() + 70), 180, 620) else math.huge, 36)
	end
	HudLayout.Watch(dock)
	player:GetAttributeChangedSignal("Objective"):Connect(dock)

	local lastAsk = 0
	task.spawn(function()
		while gui.Parent do
			local parts = {}
			if Workspace:GetAttribute("ServerMode") == "Hub" then
				table.insert(parts, if Theme.IsTouch() then "🏝️ Tap a billboard to visit  ·  ✈" else "🏝️ Zoo Island  ·  tap a billboard to visit  ·  ✈")
			else
				local plots = Workspace:FindFirstChild("ZooPlots")
				local ownerId = if plots then plots:GetAttribute("OwnerId") else nil
				local tour = Workspace:GetAttribute("TourHost") ~= nil
				local visiting = tour or (type(ownerId) == "number" and ownerId ~= 0 and ownerId ~= player.UserId)
				if visiting then
					-- Check the token now and then (cheap: the server answers from memory).
					if os.clock() - lastAsk > 20 then
						lastAsk = os.clock()
						task.spawn(function()
							local ok, result = call("Info")
							if ok and type(result) == "table" then
								tokenLeft = (result :: any).Token == true
							end
						end)
					end
					table.insert(parts, (if Theme.IsTouch() then "%s's zoo%s" else "Visiting %s's zoo%s"):format(tostring(Workspace:GetAttribute("ZooOwnerName") or "a friend"),
						if tour then " 💤" else ""))
					if tokenLeft then
						table.insert(parts, if Theme.IsTouch() then "🥉 tap a sign" else "🥉 token: tap a sign")
					end
					table.insert(parts, "✈")
				end
				-- Boosted enclosures (anyone's view).
				local boosts = Workspace:GetAttribute("ZooBoosts")
				local now = Workspace:GetServerTimeNow()
				local longest = 0
				local count = 0
				if type(boosts) == "string" and boosts ~= "" then
					for _, entry in string.split(boosts, ";") do
						local untilTime = tonumber(string.split(entry, "=")[2])
						if untilTime and untilTime > now then
							count += 1
							longest = math.max(longest, untilTime - now)
						end
					end
				end
				if count > 0 then
					table.insert(parts, if Theme.IsTouch() then ("✨ %s"):format(clock(longest)) else ("✨ %d boosted  %s"):format(count, clock(longest)))
				end
			end
			chip.Text = table.concat(parts, "  ·  ")
			chip.Visible = #parts > 0
			task.wait(1)
		end
	end)
end

return TravelMenu
