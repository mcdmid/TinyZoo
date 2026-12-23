--!strict
-- The big gacha moment (Cam, 23 Dec: "if you get an epic or legendary, you're genuinely so
-- excited"). Rare, Epic and Legendary animals go past on the reel as mystery crates. When the
-- reel lands on one, the crate flies out to the middle of a darkened screen and rattles with
-- light leaking between its planks: blue (Rare), then maybe a jump to purple (Epic), then
-- maybe another to gold (Legendary). It holds its breath, bursts open, and the animal leaps out.
--
-- Built for phones: one 3D view, plain frames for confetti (fewer on touch), and everything is
-- moved by a single per-frame function that goes away with the stage. Sounds are in Sounds.luau.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local GachaReveal = {}

export type Options = {
	Id: string,
	Name: string,
	Rarity: string,
	New: boolean?, -- first one of these they've ever won
	Note: string?, -- a line under the name ("Released · +100")
	Hint: string?, -- what a tap does at the end
	From: GuiObject?, -- the reel card the crate flies out of
	Quick: boolean?, -- Auto-roll: quicker build-up (gold always gets the full show)
	AutoClose: boolean?, -- carry on by itself instead of waiting for a tap
	OnDark: (() -> ())?, -- called once the screen is dark, to tidy up what's behind
}

-- Timings (seconds). Cam's sounds are made to these: change them together.
local FLY = 0.45
type Step = {
	Rarity: string,
	Color: Color3,
	Shake: number, -- how long it rattles in this colour
	Hold: number, -- how long it then holds its breath
	Force: number, -- how hard it rattles
	Stay: number, -- how long the animal is shown before carrying on by itself
	Guard: number, -- taps are ignored for this long after it opens, so nobody skips it by accident
	Confetti: number,
	Beams: number, -- beam transparency once open
	Title: number, -- size of the rarity's name
}
local STEPS: { Step } = {
	{ Rarity = "Rare", Color = Color3.fromRGB(86, 164, 255), Shake = 0.6, Hold = 0.2, Force = 0.5, Stay = 1.1, Guard = 0.5, Confetti = 22, Beams = 0.72, Title = 60 },
	{ Rarity = "Epic", Color = Color3.fromRGB(190, 104, 255), Shake = 0.8, Hold = 0.25, Force = 0.8, Stay = 1.9, Guard = 0.8, Confetti = 40, Beams = 0.6, Title = 74 },
	{ Rarity = "Legendary", Color = Color3.fromRGB(255, 196, 48), Shake = 1.1, Hold = 0.45, Force = 1.25, Stay = 3.4, Guard = 1.2, Confetti = 60, Beams = 0.45, Title = 80 },
}
local LEVEL: { [string]: number } = { Rare = 1, Epic = 2, Legendary = 3 }

local DESIGN_W, DESIGN_H = 720, 480 -- the stage's own size, scaled to fit the screen
local MIDDLE = Vector2.new(DESIGN_W / 2, 238)
-- The 3D view spreads past the design's edges, so planks fly right off a wide phone screen.
local VIEW_W, VIEW_H, VIEW_ANGLE = 1120, 620, 38.2
local CAMERA_FAR, CAMERA_NEAR = 24, 20 -- studs from the crate, and from the animal
local BACKDROP = Color3.fromRGB(38, 26, 52)
local WHITE = Color3.new(1, 1, 1)

-- True for the rarities that come in a mystery crate.
function GachaReveal.IsBig(rarity: string): boolean
	return LEVEL[rarity] ~= nil
end

local function reducedMotion(): boolean
	local ok, on = pcall(function()
		return GuiService.ReducedMotionEnabled
	end)
	return ok and on == true
end

local function box(parent: Instance, name: string, color: Color3, size: UDim2, position: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Size = size
	f.Position = position
	f.Parent = parent
	return f
end

-- Confetti --------------------------------------------------------------------

type Bit = { Frame: Frame, X: number, Y: number, VX: number, VY: number, Turn: number, Spin: number, Age: number, Life: number, Pull: number }

local function confettiColor(color: Color3): Color3
	local pick = math.random()
	if pick < 0.5 then
		return color
	elseif pick < 0.75 then
		return color:Lerp(WHITE, 0.6)
	end
	return ({ Theme.Sun, Theme.Berry, Theme.Leaf, Theme.Sky })[math.random(4)]
end

local function addBit(bits: { Bit }, parent: Instance, color: Color3, x: number, y: number, vx: number, vy: number, life: number, pull: number)
	local w = math.random(8, 15)
	local frame = box(parent, "Confetti", confettiColor(color), UDim2.fromOffset(w, if math.random() < 0.5 then w else math.floor(w * 0.55)), UDim2.fromOffset(x, y))
	table.insert(bits, {
		Frame = frame, X = x, Y = y, VX = vx, VY = vy, Turn = math.random(0, 360), Spin = math.random(-500, 500), Age = 0, Life = life, Pull = pull,
	})
end

local function burst(bits: { Bit }, parent: Instance, color: Color3, at: Vector2, count: number, power: number)
	for i = 1, count do
		local angle = (i / count + math.random() * 0.05) * math.pi * 2
		local speed = power * (0.45 + math.random() * 0.75)
		addBit(bits, parent, color, at.X, at.Y, math.cos(angle) * speed, math.sin(angle) * speed - power * 0.35, 0.9 + math.random() * 0.7, 1000)
	end
end

local function moveBits(bits: { Bit }, dt: number)
	for i = #bits, 1, -1 do
		local b = bits[i]
		b.Age += dt
		if b.Age >= b.Life then
			b.Frame:Destroy()
			table.remove(bits, i)
		else
			b.VY += b.Pull * dt
			b.VX *= 1 - 1.6 * dt
			b.X += b.VX * dt
			b.Y += b.VY * dt
			b.Turn += b.Spin * dt
			b.Frame.Position = UDim2.fromOffset(b.X, b.Y)
			b.Frame.Rotation = b.Turn
			b.Frame.BackgroundTransparency = math.clamp((b.Age / b.Life - 0.7) / 0.3, 0, 1)
		end
	end
end

-- A ring that races outwards and fades.
local function ring(parent: Instance, color: Color3, at: Vector2, size: number, seconds: number)
	local f = box(parent, "Ring", color, UDim2.fromOffset(40, 40), UDim2.fromOffset(at.X, at.Y))
	f.BackgroundTransparency = 1
	Theme.Round(f, 999)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 14
	stroke.Parent = f
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(f, info, { Size = UDim2.fromOffset(size, size) }):Play()
	local fade = TweenService:Create(stroke, info, { Thickness = 0, Transparency = 1 })
	fade.Completed:Once(function()
		f:Destroy()
	end)
	fade:Play()
end

-- The small celebration for a Common or Uncommon, on the reel itself: a ring and a few bits of
-- confetti from the winning card.
function GachaReveal.Pop(parent: GuiObject, at: Vector2, rarity: string)
	local color = Theme.Rarity[rarity] or Theme.Sun
	local layer = Instance.new("Frame")
	layer.Name = "Pop"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = 8
	layer.Parent = parent
	local special = rarity ~= "Common"
	ring(layer, color, at, if special then 330 else 230, 0.45)
	local bits: { Bit } = {}
	burst(bits, layer, color, at, if special then 20 else 9, if special then 520 else 380)
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt)
		moveBits(bits, math.min(dt, 0.05))
		if #bits == 0 or not layer:IsDescendantOf(game) then
			conn:Disconnect()
			layer:Destroy()
		end
	end)
end

-- The crate -------------------------------------------------------------------

type Piece = { Part: BasePart, At: CFrame, Move: Vector3, Turn: Vector3 }

local PLANK, PLANK_DARK, POST = Color3.fromRGB(222, 172, 112), Color3.fromRGB(206, 152, 94), Color3.fromRGB(160, 108, 66)

-- A wooden animal crate, 5 studs a side, with gaps between the planks for the light to leak
-- through and a paw print on the front (-Z). The glow inside is the returned part.
local function buildCrate(parent: Instance): ({ Piece }, BasePart)
	local pieces: { Piece } = {}
	local function add(size: Vector3, at: CFrame, color: Color3)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Size = size
		part.CFrame = at
		part.Color = color
		part.Parent = parent
		local out = at.Position + Vector3.new(0, 1.5, 0)
		local away = if out.Magnitude > 0.1 then out.Unit else Vector3.yAxis
		table.insert(pieces, {
			Part = part, At = at,
			-- Mostly up and sideways: planks coming at the camera would hide the animal.
			Move = away * Vector3.new(1, 1, 0.35) * (20 + math.random() * 12) + Vector3.new(0, 6, 0),
			Turn = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22,
		})
	end
	for side = 0, 3 do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		for row = -1, 1 do
			add(Vector3.new(4.4, 1.2, 0.3), turn * CFrame.new(0, row * 1.5, -2.25), if row == 0 then PLANK_DARK else PLANK)
		end
		add(Vector3.new(0.8, 5, 0.8), turn * CFrame.new(2.2, 0, -2.2), POST)
	end
	for i = -1, 1 do
		add(Vector3.new(1.4, 0.4, 5), CFrame.new(i * 1.65, 2.6, 0), if i == 0 then PLANK_DARK else PLANK)
	end
	-- Paw print: one pad and four toes.
	add(Vector3.new(1.3, 1, 0.2), CFrame.new(0, -0.45, -2.5), POST)
	for i, x in { -0.95, -0.35, 0.35, 0.95 } do
		add(Vector3.new(0.45, 0.6, 0.2), CFrame.new(x, if i == 1 or i == 4 then 0.35 else 0.8, -2.5), POST)
	end
	local glow = Instance.new("Part")
	glow.Name = "Glow"
	glow.Anchored = true
	glow.Material = Enum.Material.Neon
	glow.Size = Vector3.new(4.2, 4.6, 4.2)
	glow.Color = WHITE
	glow.Parent = parent
	return pieces, glow
end

-- The same crate as a flat little picture, for the reel (no 3D view, so the reel stays light).
function GachaReveal.CrateIcon(parent: GuiObject)
	local crate = box(parent, "Crate", Color3.fromRGB(255, 244, 190), UDim2.fromOffset(84, 84), UDim2.fromScale(0.5, 0.5))
	Theme.Round(crate, 10)
	Theme.Stroke(crate, 5, POST)
	for i = 0, 2 do
		local plank = box(crate, "Plank", if i == 1 then PLANK_DARK else PLANK, UDim2.new(1, 0, 0, 24), UDim2.new(0.5, 0, 0, 14 + i * 28))
		Theme.Round(plank, 4)
	end
	local mark = Theme.Label(crate, "?", UDim2.fromScale(1, 0.86), UDim2.fromScale(0, 0.05))
	mark.TextColor3 = WHITE
	mark.ZIndex = 2
	local edge = Instance.new("UIStroke")
	edge.Color = POST
	edge.Thickness = 4
	edge.Parent = mark
end

-- The stage -------------------------------------------------------------------

-- "LEGENDARY!" one letter at a time, each slamming down into place.
local function slamTitle(parent: Instance, text: string, size: number, color: Color3)
	local widths = {}
	local total = 0
	for i = 1, #text do
		local w = TextService:GetTextSize(string.sub(text, i, i), size, Theme.Font, Vector2.new(1000, 1000)).X
		widths[i] = w
		total += w
	end
	local x = (DESIGN_W - total) / 2
	for i = 1, #text do
		local label = Instance.new("TextLabel")
		label.Name = "Letter" .. i
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Size = UDim2.fromOffset(widths[i] + 20, size + 10)
		label.Position = UDim2.fromOffset(x + widths[i] / 2, 78)
		label.Rotation = math.random(-5, 5)
		label.Font = Theme.Font
		label.TextSize = size
		label.TextColor3 = color:Lerp(WHITE, 0.25)
		label.Text = string.sub(text, i, i)
		label.TextTransparency = 1
		label.ZIndex = 6
		label.Parent = parent
		x += widths[i]
		local edge = Instance.new("UIStroke")
		edge.Color = BACKDROP
		edge.Thickness = 5
		edge.Transparency = 1
		edge.Parent = label
		local scale = Instance.new("UIScale")
		scale.Scale = 2.6
		scale.Parent = label
		task.delay((i - 1) * 0.045, function()
			label.TextTransparency = 0
			edge.Transparency = 0
			TweenService:Create(scale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
	end
end

local function popIn(gui: GuiObject, from: number)
	local scale = Instance.new("UIScale")
	scale.Scale = from
	scale.Parent = gui
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

-- Plays the whole crate reveal over a ScreenGui and waits until it's done (a tap, or by itself
-- with AutoClose). Returns false if the gui was closed part-way through.
function GachaReveal.Play(gui: ScreenGui, options: Options): boolean
	local level = LEVEL[options.Rarity] or 1
	local final = STEPS[level]
	local calm = reducedMotion()
	local few = if Theme.IsTouch() then 0.6 else 1

	-- A button, so taps don't reach the panel underneath.
	local stage = Instance.new("TextButton")
	stage.Name = "Reveal"
	stage.Text = ""
	stage.AutoButtonColor = false
	stage.BackgroundColor3 = BACKDROP
	stage.BackgroundTransparency = 1
	stage.BorderSizePixel = 0
	stage.Size = UDim2.fromScale(1, 1)
	stage.ZIndex = 20
	stage.ClipsDescendants = true
	stage.Parent = gui

	local content = box(stage, "Content", WHITE, UDim2.fromOffset(DESIGN_W, DESIGN_H), UDim2.fromScale(0.5, 0.5))
	content.BackgroundTransparency = 1
	local fit = Instance.new("UIScale")
	fit.Parent = content
	local function refit()
		local size = stage.AbsoluteSize
		fit.Scale = math.clamp(math.min(size.X / DESIGN_W, size.Y / DESIGN_H), 0.3, 1.6)
	end
	refit()
	stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)

	-- Beams and a soft glow behind the crate.
	local beams = box(content, "Beams", WHITE, UDim2.fromOffset(1, 1), UDim2.fromOffset(MIDDLE.X, MIDDLE.Y))
	beams.BackgroundTransparency = 1
	local beamBars: { Frame } = {}
	for i = 1, 7 do
		local bar = box(beams, "Beam", WHITE, UDim2.fromOffset(if i % 2 == 0 then 34 else 62, 1500), UDim2.fromScale(0.5, 0.5))
		bar.Rotation = i * 180 / 7
		bar.BackgroundTransparency = 1
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = bar
		beamBars[i] = bar
	end
	local glows: { Frame } = {}
	for i, size in { 430, 320, 220 } do
		local g = box(content, "Glow", WHITE, UDim2.fromOffset(size, size), UDim2.fromOffset(MIDDLE.X, MIDDLE.Y))
		g.BackgroundTransparency = 1
		Theme.Round(g, 999)
		glows[i] = g
	end

	-- The 3D view: the crate, then the animal.
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.AnchorPoint = Vector2.new(0.5, 0.5)
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromOffset(VIEW_W, VIEW_H)
	view.Position = UDim2.fromOffset(MIDDLE.X, MIDDLE.Y)
	view.Ambient = Color3.fromRGB(190, 190, 190)
	view.LightColor = Color3.fromRGB(255, 250, 240)
	view.LightDirection = Vector3.new(-0.6, -1, 0.8)
	view.ZIndex = 3
	local camera = Instance.new("Camera")
	camera.FieldOfView = VIEW_ANGLE
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = content
	local punch = Instance.new("UIScale")
	punch.Parent = view
	local pieces, glow = buildCrate(view)

	local front = box(content, "Front", WHITE, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	front.BackgroundTransparency = 1
	front.ZIndex = 5
	local flash = box(stage, "Flash", WHITE, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	flash.BackgroundTransparency = 1
	flash.ZIndex = 9

	-- What it could be so far, under the crate: "Rare…", "Epic…!", "LEGENDARY?!"
	local guess = Theme.Label(content, "", UDim2.fromOffset(400, 40), UDim2.fromOffset(MIDDLE.X - 200, 396))
	guess.ZIndex = 4
	guess.TextStrokeColor3 = BACKDROP
	guess.TextStrokeTransparency = 0.4

	-- Coins stay in sight (Cam, 22 Dec).
	local player = Players.LocalPlayer
	local wallet = Instance.new("Frame")
	wallet.Name = "Wallet"
	wallet.AnchorPoint = Vector2.new(0.5, 0)
	wallet.Position = UDim2.fromOffset(DESIGN_W / 2, 4)
	wallet.Size = UDim2.fromOffset(0, 28)
	wallet.AutomaticSize = Enum.AutomaticSize.X
	wallet.BackgroundColor3 = Theme.Panel
	wallet.ZIndex = 7
	wallet.Parent = content
	Theme.Round(wallet, 999)
	Theme.Pad(wallet, 4, 14, 4, 8)
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 7)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = wallet
	Theme.CoinIcon(wallet, 20)
	local coins = Theme.Label(wallet, "", UDim2.fromOffset(0, 20), UDim2.new())
	coins.AutomaticSize = Enum.AutomaticSize.X
	coins.TextScaled = false
	coins.TextSize = 19
	coins.LayoutOrder = 2
	local function showCoins()
		local amount = player:GetAttribute("Coins")
		coins.Text = Economy.Format(if type(amount) == "number" then amount else 0)
	end
	showCoins()
	local coinConn = player:GetAttributeChangedSignal("Coins"):Connect(showCoins)

	-- Everything that moves, moved once a frame.
	local color, targetColor = STEPS[1].Color, STEPS[1].Color
	local beamShow, beamTarget = 0, 0
	local rattle = 0 -- how hard the crate is rattling
	local quake = 0 -- screen shake, dying away
	local clock = 0
	local opened: number? = nil -- clock when it burst
	local bits: { Bit } = {}
	local animal: BasePart? = nil
	local animalSize = Vector3.one
	local lookFrom = Vector3.new(0.42, 0.3, -1).Unit
	local distance = CAMERA_FAR
	local lookY = 0.3
	local rng = Random.new()

	local function step(rawDt: number)
		local dt = math.min(rawDt, 0.05)
		clock += dt
		color = color:Lerp(targetColor, math.min(1, dt * 14))
		beamShow += (beamTarget - beamShow) * math.min(1, dt * 8)
		beams.Rotation += dt * (if opened then 26 else 60)
		for _, bar in beamBars do
			bar.BackgroundColor3 = color
			bar.BackgroundTransparency = 1 - beamShow
		end
		local pulse = 0.5 + 0.5 * math.sin(clock * 9)
		for i, g in glows do
			g.BackgroundColor3 = color:Lerp(WHITE, (i - 1) * 0.2)
			g.BackgroundTransparency = 1 - beamShow * (0.28 + 0.12 * pulse)
		end
		glow.Color = color:Lerp(WHITE, 0.25 + 0.3 * pulse)

		if opened then
			local t = clock - (opened :: number)
			-- Planks fly apart and fade.
			if #pieces > 0 then
				for _, p in pieces do
					local fall = p.Move * t + Vector3.new(0, -26 * t * t, 0)
					p.Part.CFrame = CFrame.new(fall) * p.At * CFrame.Angles(p.Turn.X * t, p.Turn.Y * t, p.Turn.Z * t)
					p.Part.Transparency = math.clamp((t - 0.3) / 0.35, 0, 1)
				end
				if t > 0.65 then
					for _, p in pieces do
						p.Part:Destroy()
					end
					table.clear(pieces)
				end
			end
			-- The animal leaps up spinning, lands with a squash, then sways to show itself off.
			local a = animal
			if a then
				local LEAP = 0.7
				local grow = math.min(1, 0.35 + t * 3.2)
				local y, yaw, squash = 0, 0, 0
				if t < LEAP then
					local k = t / LEAP
					y = 4 * 2 * k * (1 - k)
					yaw = (1 - (1 - k) ^ 2) * math.pi * 2
				else
					local s = t - LEAP
					squash = 0.24 * math.exp(-6 * s) * math.cos(s * 17)
					yaw = math.sin(s * 1.5) * 0.4
					y = math.max(0, math.sin(s * 3.2)) ^ 2 * 0.35 * math.min(1, s)
				end
				local size = animalSize * grow * Vector3.new(1 + squash * 0.6, 1 - squash, 1 + squash * 0.6)
				a.Size = size
				a.CFrame = CFrame.new(0, y - (animalSize.Y - size.Y) / 2, 0) * CFrame.Angles(0, yaw, 0)
			end
			distance += (CAMERA_NEAR - distance) * math.min(1, dt * 5)
			lookY += (0.45 - lookY) * math.min(1, dt * 5) -- a little lower, clear of the title
		else
			local r = if calm then rattle * 0.3 else rattle
			local hop = math.abs(math.sin(clock * 19)) * 0.45 * r
			local at = CFrame.new(rng:NextNumber(-0.12, 0.12) * r, hop, 0)
				* CFrame.Angles(0, math.sin(clock * 31) * 0.07 * r, math.sin(clock * 38) * 0.11 * r)
			for _, p in pieces do
				p.Part.CFrame = at * p.At
			end
			glow.CFrame = at
		end
		camera.CFrame = CFrame.lookAt(lookFrom * distance, Vector3.new(0, lookY, 0))

		quake *= math.exp(-7 * dt)
		local q = if calm then 0 else quake + (if opened then 0 else rattle * 2.5)
		content.Position = UDim2.new(0.5, rng:NextNumber(-q, q), 0.5, rng:NextNumber(-q, q))
		moveBits(bits, dt)
	end
	local stepConn = RunService.RenderStepped:Connect(step)

	-- Taps: before it opens, skip the build-up. After, carry on.
	local skip, tapped = false, false
	stage.Activated:Connect(function()
		if opened then
			tapped = true
		elseif clock > 0.25 then
			skip = true
		end
	end)

	local function alive(): boolean
		return stage:IsDescendantOf(game)
	end
	local function pause(seconds: number)
		local till = clock + seconds
		while clock < till and not skip and alive() do
			RunService.RenderStepped:Wait()
		end
	end
	local function cleanUp()
		stepConn:Disconnect()
		coinConn:Disconnect()
		stage:Destroy()
	end

	-- 1. The crate flies out of its card and thuds down in the middle.
	Sounds.Crate("Up")
	local fast = if options.Quick then 0.5 else 1
	local fly = TweenInfo.new(FLY * fast, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local from = options.From
	if from then
		local centre = from.AbsolutePosition + from.AbsoluteSize / 2 - (stage.AbsolutePosition + stage.AbsoluteSize / 2)
		view.Position = UDim2.fromOffset(DESIGN_W / 2 + centre.X / fit.Scale, DESIGN_H / 2 + centre.Y / fit.Scale)
	end
	punch.Scale = 0.36
	step(0)
	TweenService:Create(stage, TweenInfo.new(0.3 * fast), { BackgroundTransparency = 0.08 }):Play()
	TweenService:Create(view, fly, { Position = UDim2.fromOffset(MIDDLE.X, MIDDLE.Y) }):Play()
	TweenService:Create(punch, fly, { Scale = 1 }):Play()
	pause(FLY * fast)
	if not alive() then
		cleanUp()
		return false
	end
	if options.OnDark then
		options.OnDark()
	end
	Sounds.Crate("Thud")
	quake = 8

	-- 2. Rattle, hold... and either jump up a colour or burst.
	for i = 1, level do
		local s = STEPS[i]
		if skip or not alive() then
			break
		end
		-- Auto-roll hurries through blue and purple, but gold is always worth the wait.
		local hurry = if i < 3 then fast else 1
		targetColor = s.Color
		beamTarget = 0.16 + i * 0.1
		if i > 1 then
			Sounds.Crate("Jump", i)
			quake = 6 + i * 5
			ring(content, s.Color, MIDDLE, 420 + i * 150, 0.5)
			burst(bits, front, s.Color, MIDDLE, math.floor((8 + i * 4) * few), 560)
			punch.Scale = 1.12 + i * 0.06
			TweenService:Create(punch, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 + (i - 1) * 0.08 }):Play()
		end
		guess.Text = ({ "Rare…", "Epic…!", "LEGENDARY?!" })[i]
		guess.TextColor3 = s.Color:Lerp(WHITE, 0.35)
		rattle = s.Force
		Sounds.Crate("Rattle", i, s.Shake * hurry)
		pause(s.Shake * hurry)
		rattle = 0
		beamTarget *= 0.35
		if i == 3 and not skip then
			Sounds.Crate("Breath")
		end
		pause(s.Hold * hurry)
	end
	if not alive() then
		cleanUp()
		return false
	end

	-- 3. Open!
	skip = false
	rattle = 0
	guess:Destroy()
	color, targetColor = final.Color, final.Color
	beamTarget = 1 - final.Beams
	beamShow = 0.8
	quake = 8 + level * 7
	glow:Destroy()
	local template = ModelView.Template(options.Id)
	if template then
		local part = template:Clone()
		part.Anchored = true
		-- Small and big animals fill the stage alike.
		animalSize = part.Size * ((7.1 + level * 0.35) / part.Size.Magnitude)
		part.Parent = view
		animal = part
	end
	opened = clock
	punch.Scale = 1
	step(0)
	Sounds.Crate("Open", level)
	flash.BackgroundTransparency = if calm then 0.6 else 0.1
	flash.BackgroundColor3 = final.Color:Lerp(WHITE, 0.7)
	TweenService:Create(flash, TweenInfo.new(0.22 + level * 0.08, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	ring(content, WHITE, MIDDLE, 760, 0.55)
	ring(content, final.Color, MIDDLE, 1000, 0.8)
	burst(bits, front, final.Color, MIDDLE, math.floor(final.Confetti * few), 620 + level * 120)

	slamTitle(front, string.upper(options.Rarity) .. "!", final.Title, final.Color)
	local name = Theme.Label(front, options.Name, UDim2.fromOffset(DESIGN_W - 80, 46), UDim2.fromOffset(40, 390))
	name.TextColor3 = WHITE
	name.ZIndex = 6
	local nameEdge = Instance.new("UIStroke")
	nameEdge.Color = BACKDROP
	nameEdge.Thickness = 4
	nameEdge.Parent = name
	popIn(name, 0.2)

	local openedAt = clock
	-- 4. Extras, while the animal shows off.
	task.spawn(function()
		pause(0.55)
		if options.New and alive() then
			local tag = Theme.Chip(front, "NEW!", Theme.Berry, 24)
			tag.Name = "New"
			tag.Font = Theme.Font
			tag.TextColor3 = WHITE
			tag.AnchorPoint = Vector2.new(0.5, 0.5)
			tag.Position = UDim2.fromOffset(MIDDLE.X + 185, 170)
			tag.Rotation = 12
			tag.ZIndex = 7
			Theme.Stroke(tag, 3, WHITE)
			popIn(tag, 2.4)
			Sounds.Crate("New")
		end
		if level == 3 then
			-- Legendary: big stars pop up round the animal and confetti keeps falling.
			Sounds.Crate("Shower")
			for i, spot in { Vector2.new(-210, -60), Vector2.new(200, 60), Vector2.new(-180, 90), Vector2.new(250, -100), Vector2.new(-280, 20) } do
				if not alive() then
					return
				end
				local star = Theme.Star(front, if i % 2 == 0 then 38 else 54, true)
				star.AnchorPoint = Vector2.new(0.5, 0.5)
				star.Position = UDim2.fromOffset(MIDDLE.X + spot.X, MIDDLE.Y + spot.Y)
				star.Rotation = math.random(-18, 18)
				popIn(star, 0)
				pause(0.09)
			end
			local till = clock + 2
			while clock < till and alive() do
				addBit(bits, front, final.Color, math.random(-120, DESIGN_W + 120), -40, math.random(-60, 60), math.random(120, 260), 2.2, 160)
				pause(0.05 / few)
			end
		end
	end)

	pause(final.Guard)
	tapped = false
	local shown = clock - openedAt
	local footer = options.Note or (if options.AutoClose then nil else options.Hint or ("%s to carry on"):format(Theme.Verb()))
	if footer and alive() then
		local hint = Theme.Label(front, footer, UDim2.fromOffset(DESIGN_W - 80, 26), UDim2.fromOffset(40, 440))
		hint.TextColor3 = WHITE
		hint.TextTransparency = 1
		hint.ZIndex = 6
		TweenService:Create(hint, TweenInfo.new(0.3), { TextTransparency = 0.15 }):Play()
	end
	while alive() and not tapped do
		if options.AutoClose and clock - openedAt >= math.max(shown, final.Stay * (if level < 3 then (if options.Quick then 0.8 else 1) else 1)) then
			break
		end
		RunService.RenderStepped:Wait()
	end
	if not alive() then
		cleanUp()
		return false
	end
	local out = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	TweenService:Create(fit, out, { Scale = fit.Scale * 0.5 }):Play()
	TweenService:Create(stage, out, { BackgroundTransparency = 1 }):Play()
	task.wait(0.16)
	cleanUp()
	return true
end

return GachaReveal
