--!strict
-- The big gacha moment (Cam, 23 Dec: "if you get an epic or legendary, you're genuinely so
-- excited"). Every card on the reel is the same mystery crate. The one it lands on flies out
-- and rattles with light leaking between its planks: plain wood (Common), then maybe a jump to
-- green (Uncommon), blue (Rare), purple (Epic) and gold (Legendary), crate and all, the room
-- darkening as it climbs.
-- It holds its breath, bursts open, and the animal leaps out. Common and Uncommon are quick.
--
-- Built for phones: the crate and the animal are real 3D things on a stage of their own, because
-- a ViewportFrame looks choppy on phones (RevealScene). Confetti is plain frames (fewer on touch),
-- and everything is moved by a single per-frame function that goes away with the stage. Sounds
-- are in Sounds.luau.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Crate = require(script.Parent:WaitForChild("Crate"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local RevealScene = require(script.Parent:WaitForChild("RevealScene"))
local ChristmasHats = require(script.Parent.Parent:WaitForChild("World"):WaitForChild("ChristmasHats"))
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
}

-- Timings (seconds). Cam's sounds are made to these: change them together.
local FLY = 0.45
-- Every crate starts the same way (Cam, 24 Dec: even a Common needs a build-up): it sits still,
-- something inside knocks, knocks again harder, and then the rattling starts.
local REST, KNOCK = 0.2, 0.3
local LEAP = 0.7 -- the animal jumps out and lands
local HOLD = 2 -- then it stays at least this long, whatever is tapped (Cam, 24 Dec)
local MAX_WAIT = 6 -- on a slow connection the crate keeps rattling this long for its animal to download
type Step = {
	Rarity: string,
	Color: Color3,
	Shake: number, -- how long it rattles in this colour
	Hold: number, -- how long it then holds its breath
	Force: number, -- how hard it rattles
	Extra: number, -- on Auto-roll, how much longer than HOLD it stays before carrying on by itself
	Confetti: number,
	Dim: number, -- how light the room still is
	Beams: number, -- beam transparency once open
	Title: number, -- size of the rarity's name
}
local STEPS: { Step } = {
	{ Rarity = "Common", Color = Color3.fromRGB(214, 222, 198), Shake = 0.42, Hold = 0.18, Force = 0.45, Extra = 0, Confetti = 10, Dim = 0.2, Beams = 0.9, Title = 46 },
	{ Rarity = "Uncommon", Color = Color3.fromRGB(122, 218, 98), Shake = 0.35, Hold = 0.12, Force = 0.4, Extra = 0, Confetti = 16, Dim = 0.17, Beams = 0.8, Title = 52 },
	{ Rarity = "Rare", Color = Color3.fromRGB(86, 164, 255), Shake = 0.6, Hold = 0.2, Force = 0.5, Extra = 0, Confetti = 22, Dim = 0.14, Beams = 0.72, Title = 60 },
	{ Rarity = "Epic", Color = Color3.fromRGB(190, 104, 255), Shake = 0.8, Hold = 0.25, Force = 0.8, Extra = 0, Confetti = 40, Dim = 0.09, Beams = 0.6, Title = 74 },
	{ Rarity = "Legendary", Color = Color3.fromRGB(255, 196, 48), Shake = 1.1, Hold = 0.45, Force = 1.25, Extra = 0.7, Confetti = 60, Dim = 0.05, Beams = 0.45, Title = 80 },
}
local LEVEL: { [string]: number } = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }
local GUESS = { "What's inside?", "Uncommon…", "Rare…", "Epic…!", "LEGENDARY?!" }

local DESIGN_W, DESIGN_H = 720, 480 -- the stage's own size, scaled to fit the screen
local MIDDLE = Vector2.new(DESIGN_W / 2, DESIGN_H / 2)
-- The 3D view spreads past the design's edges, so planks fly right off a wide phone screen.
local VIEW_W, VIEW_H, VIEW_ANGLE = 1120, 620, 38.2
local CAMERA_FAR, CAMERA_NEAR = 24, 20 -- studs from the crate, and from the animal
local LOOK_Y = 0.3 -- how high it looks at the crate
-- A warm charcoal, which is no rarity's colour: on purple every pull looked Epic (Cam, 24 Dec).
local BACKDROP = Color3.fromRGB(32, 27, 25)
local LIT = Color3.fromRGB(68, 59, 53) -- the backdrop before the room darkens
local PAINT = 0.12 -- how long the crate takes to change colour
local SWAP_FRAMES = 3 -- how long the flat crate stays over the 3D one, so there's never a gap
local WHITE = Color3.new(1, 1, 1)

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

-- The crate's planks when it bursts ----------------------------------------------

type Piece = { At: CFrame, Move: Vector3, Turn: Vector3 }

-- How each piece of the crate flies off: mostly up and sideways, because planks coming at the
-- camera would hide the animal.
local function flying(crate: { Crate.Piece }): { Piece }
	local pieces: { Piece } = {}
	for i, piece in crate do
		local out = piece.At.Position + Vector3.new(0, 1.5, 0)
		local away = if out.Magnitude > 0.1 then out.Unit else Vector3.yAxis
		pieces[i] = {
			At = piece.At,
			Move = away * Vector3.new(1, 1, 0.35) * (20 + math.random() * 12) + Vector3.new(0, 6, 0),
			Turn = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22,
		}
	end
	return pieces
end

-- How dark the room is at each step.
local function room(step: Step): Color3
	return BACKDROP:Lerp(LIT, step.Dim / STEPS[1].Dim)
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
	stage.BackgroundColor3 = room(STEPS[1])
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

	-- The stage the crate opens on. It starts showing when the crate lands.
	local scene = RevealScene.New(VIEW_H, VIEW_ANGLE, room(STEPS[1]))
	local function fitScene()
		-- Measured from this gui's own corner, as the camera does. AbsolutePosition alone starts below
		-- Roblox's top bar, which put the crate and the animal too high (Cam, 24 Dec).
		scene:Fit(fit.Scale, stage.AbsolutePosition - gui.AbsolutePosition + stage.AbsoluteSize / 2)
	end
	stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		refit()
		fitScene()
	end)
	-- What's behind the crate, measured like content.
	local back = box(scene.Back, "Content", WHITE, UDim2.fromOffset(DESIGN_W, DESIGN_H), UDim2.fromScale(0.5, 0.5))
	back.BackgroundTransparency = 1

	-- Beams and a soft glow behind the crate.
	local beams = box(back, "Beams", WHITE, UDim2.fromOffset(1, 1), UDim2.fromOffset(MIDDLE.X, MIDDLE.Y))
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
		local g = box(back, "Glow", WHITE, UDim2.fromOffset(size, size), UDim2.fromOffset(MIDDLE.X, MIDDLE.Y))
		g.BackgroundTransparency = 1
		Theme.Round(g, 999)
		glows[i] = g
	end

	-- A flat picture of the crate, for flying out of its card over the menu. Nothing inside it
	-- moves, so it slides along smoothly.
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.AnchorPoint = Vector2.new(0.5, 0.5)
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromOffset(VIEW_W, VIEW_H)
	view.Position = UDim2.fromOffset(MIDDLE.X, MIDDLE.Y)
	Crate.Light(view)
	view.ZIndex = 3
	local camera = Instance.new("Camera")
	camera.FieldOfView = VIEW_ANGLE
	camera.CFrame = CFrame.lookAt(Crate.LookFrom * CAMERA_FAR, Vector3.new(0, LOOK_Y, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	Crate.Build(view)
	view.Parent = content
	local flyScale = Instance.new("UIScale")
	flyScale.Parent = view

	-- The real crate on the stage.
	local built, glow = Crate.Build(scene.Folder)
	local pieces = flying(built)
	local parts: { BasePart } = {}
	for i, piece in built do
		parts[i] = piece.Part
	end
	table.insert(parts, glow) -- last, so it lines up with nothing in pieces
	-- The animal waits inside the crate, tiny and hidden by the glowing block, so it's already
	-- downloaded and drawn when the crate bursts.
	ModelView.Load({ options.Id })
	local inside: BasePart? = nil
	local template = ModelView.Template(options.Id)
	if template then
		local part = template:Clone()
		part.Size = template.Size * (0.5 / template.Size.Magnitude)
		part.Parent = scene.Folder
		inside = part
		table.insert(parts, part)
	end
	for _, part in parts do
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
	end

	local front = box(content, "Front", WHITE, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	front.BackgroundTransparency = 1
	front.ZIndex = 5
	local flash = box(stage, "Flash", WHITE, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	flash.BackgroundTransparency = 1
	flash.ZIndex = 9

	-- What it could be so far, under the crate: see GUESS
	local guess = Theme.Label(content, "", UDim2.fromOffset(400, 40), UDim2.fromOffset(MIDDLE.X - 200, 408))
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
	local knock = 0 -- a single knock from inside, dying away
	local quake = 0 -- screen shake, dying away
	local clock = 0
	local opened: number? = nil -- clock when it burst
	local bits: { Bit } = {}
	local animal: BasePart? = nil
	local animalSize = Vector3.one
	local animalDrop = 0 -- how far down it stands, to leave room for a hat
	local drawnSize = Vector3.zero
	local punch = Instance.new("NumberValue") -- how big the crate looks
	punch.Value = 1
	local onStage = false
	local coat, painted = 1, 1 -- the rarity the crate is turning into, and how far along it is
	local still = false -- the crate is at rest and already placed
	local lookFrom = Crate.LookFrom
	local distance = CAMERA_FAR
	local lookY = LOOK_Y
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

		local origin = scene.Origin
		if not onStage then
			-- Still flying: nothing to move in 3D yet.
		elseif opened then
			local t = clock - (opened :: number)
			-- Planks fly apart and fade.
			if #pieces > 0 then
				local cframes: { CFrame } = {}
				local clear = math.clamp((t - 0.3) / 0.35, 0, 1)
				for i, p in pieces do
					local fall = p.Move * t + Vector3.new(0, -26 * t * t, 0)
					cframes[i] = origin * CFrame.new(fall) * p.At * CFrame.Angles(p.Turn.X * t, p.Turn.Y * t, p.Turn.Z * t)
					parts[i].Transparency = clear
				end
				Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
				if t > 0.65 then
					for _, part in parts do
						part:Destroy()
					end
					table.clear(parts)
					table.clear(pieces)
				end
			end
			-- The animal leaps up spinning, lands with a squash, then sways to show itself off.
			local a = animal
			if a then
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
				-- Resizing is the slow part, so stop once the landing has settled.
				if (size - drawnSize).Magnitude > 0.004 then
					drawnSize = size
					a.Size = size
				end
				a.CFrame = origin * CFrame.new(0, y - animalDrop - (animalSize.Y - size.Y) / 2, 0) * CFrame.Angles(0, yaw, 0)
			end
			distance += (CAMERA_NEAR - distance) * math.min(1, dt * 5)
			lookY += (0.45 - lookY) * math.min(1, dt * 5) -- a little lower, clear of the title
		else
			if painted < 1 then
				painted = math.min(1, painted + dt / PAINT)
				Crate.Paint(built, coat - 1, coat, painted)
			end
			knock *= math.exp(-9 * dt)
			local r = (rattle + knock) * (if calm then 0.3 else 1)
			local hop = math.abs(math.sin(clock * 19)) * 0.45 * r
			local at = CFrame.new(rng:NextNumber(-0.12, 0.12) * r, hop, 0)
				* CFrame.Angles(0, math.sin(clock * 31) * 0.07 * r, math.sin(clock * 38) * 0.11 * r)
			if r > 0.002 or not still then
				still = r <= 0.002
				local cframes: { CFrame } = {}
				for i in parts do
					local p = pieces[i]
					cframes[i] = origin * at * (if p then p.At else CFrame.identity)
				end
				Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end

		quake *= math.exp(-7 * dt)
		local q = if calm then 0 else quake + (if opened then 0 else rattle * 2.5)
		local jolt = Vector2.new(rng:NextNumber(-q, q), rng:NextNumber(-q, q))
		content.Position = UDim2.new(0.5, jolt.X * fit.Scale, 0.5, jolt.Y * fit.Scale)
		scene:Look(lookFrom * (distance / punch.Value), Vector3.new(0, lookY, 0), jolt)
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
		scene:Destroy()
		punch:Destroy()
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
	flyScale.Scale = 0.36
	step(0)
	if from then
		from.Visible = false -- it's this one that flies out
	end
	TweenService:Create(stage, TweenInfo.new(0.3 * fast), { BackgroundTransparency = 0 }):Play()
	TweenService:Create(view, fly, { Position = UDim2.fromOffset(MIDDLE.X, MIDDLE.Y) }):Play()
	TweenService:Create(flyScale, fly, { Scale = 1 }):Play()
	pause(FLY * fast)
	if not alive() then
		cleanUp()
		return false
	end
	-- It lands on the real stage. The flat crate stays in front for a few frames meanwhile.
	scene:Show(gui, stage)
	onStage = true
	step(0)
	fitScene()
	step(0)
	stage.BackgroundTransparency = 0
	view.Position = UDim2.fromOffset(MIDDLE.X, MIDDLE.Y)
	flyScale.Scale = 1
	task.spawn(function()
		for _ = 1, SWAP_FRAMES do
			RunService.RenderStepped:Wait()
		end
		view:Destroy()
		stage.BackgroundTransparency = 1
	end)
	Sounds.Crate("Thud")
	quake = 8

	-- 2. Rattle, hold... and either jump up a colour or burst.
	for i = 1, level do
		local s = STEPS[i]
		if skip or not alive() then
			break
		end
		-- Auto-roll hurries through the others, but gold is always worth the wait.
		local hurry = if i < 5 then fast else 1
		targetColor = s.Color
		beamTarget = 0.06 + i * 0.08
		TweenService:Create(scene.Back, TweenInfo.new(0.25), { BackgroundColor3 = room(s) }):Play()
		if i > 1 then
			Sounds.Crate("Jump", i)
			coat, painted = i, 0
			quake = 2 + i * 4
			ring(back, s.Color, MIDDLE, 240 + i * 130, 0.5)
			burst(bits, front, s.Color, MIDDLE, math.floor((2 + i * 3.5) * few), 380 + i * 40)
			punch.Value = 1.08 + i * 0.045
			TweenService:Create(punch, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 + (i - 1) * 0.04 }):Play()
		end
		guess.Text = GUESS[i]
		guess.TextColor3 = s.Color:Lerp(WHITE, 0.35)
		if i == 1 then
			pause(REST * hurry)
			for n = 1, 2 do
				if skip or not alive() then
					break
				end
				Sounds.Crate("Thud")
				knock = 0.4 + n * 0.35
				quake = 2 + n * 2
				beamShow = 0.12 + n * 0.12 -- light flashes out between the planks
				punch.Value = 1.03 + n * 0.03
				TweenService:Create(punch, TweenInfo.new(KNOCK * hurry, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 }):Play()
				pause(KNOCK * hurry)
			end
			if skip or not alive() then
				break
			end
			-- Then it swells, brighter and brighter, until it can't hold any more.
			beamTarget = 0.26
			TweenService:Create(punch, TweenInfo.new((s.Shake + s.Hold) * hurry, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 1.08 }):Play()
		end
		rattle = s.Force
		Sounds.Crate("Rattle", i, s.Shake * hurry)
		pause(s.Shake * hurry)
		rattle = 0
		if i > 1 then
			beamTarget *= 0.35
		end
		if i == 5 and not skip then
			Sounds.Crate("Breath")
		end
		pause(s.Hold * hurry)
	end
	-- Never open on nothing: if the animal is still downloading, keep rattling. A tap can't skip this.
	local waitTill = clock + MAX_WAIT
	local nextRattle = 0
	while alive() and clock < waitTill and ModelView.IsLoading(options.Id) do
		rattle = final.Force * 0.6
		if clock >= nextRattle then
			nextRattle = clock + 0.6
			Sounds.Crate("Rattle", if skip then 1 else level, 0.6)
		end
		RunService.RenderStepped:Wait()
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
	quake = 2 + level * 5
	-- From here parts is just the planks.
	while #parts > #pieces do
		table.remove(parts)
	end
	glow:Destroy()
	Crate.Paint(built, level, level, 1) -- a tap can skip some of the climb
	if inside then
		-- Small and big animals fill the stage alike.
		animalSize = inside.Size * ((6.4 + level * 0.35) / inside.Size.Magnitude)
		-- With a Christmas hat on, the two together are as tall as the animal would have been.
		local hat = ChristmasHats.Wear(inside)
		animalDrop = animalSize.Y * hat / (1 + hat) / 2
		animalSize /= 1 + hat
		animal = inside
	end
	opened = clock
	punch.Value = 1
	step(0)
	Sounds.Crate("Open", level)
	-- Common and Uncommon get a soft glint: the full flash belongs to the rare ones.
	flash.BackgroundTransparency = if calm then 0.7 else ({ 0.75, 0.6, 0.3, 0.15, 0.1 })[level]
	flash.BackgroundColor3 = final.Color:Lerp(WHITE, 0.7)
	TweenService:Create(flash, TweenInfo.new(0.15 + level * 0.06, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	ring(back, WHITE, MIDDLE, 360 + level * 80, 0.55)
	ring(back, final.Color, MIDDLE, 400 + level * 120, 0.8)
	burst(bits, front, final.Color, MIDDLE, math.floor(final.Confetti * few), 460 + level * 105)

	slamTitle(front, string.upper(options.Rarity) .. (if level > 1 then "!" else ""), final.Title, final.Color)
	local name = Theme.Label(front, options.Name, UDim2.fromOffset(DESIGN_W - 80, 46), UDim2.fromOffset(40, 400))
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
		pause(if level < 3 then 0.25 else 0.55)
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
		if level == 5 then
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

	local function footer(text: string)
		local label = Theme.Label(front, text, UDim2.fromOffset(DESIGN_W - 80, 26), UDim2.fromOffset(40, 446))
		label.TextColor3 = WHITE
		label.TextTransparency = 1
		label.ZIndex = 6
		TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 0.15 }):Play()
	end
	pause(LEAP)
	if options.Note and alive() then
		footer(options.Note)
	end
	pause(HOLD)
	tapped = false -- taps up to now don't count, so skipping the build-up can't skip the animal too
	if not options.Note and not options.AutoClose and alive() then
		footer(options.Hint or ("%s to carry on"):format(Theme.Verb()))
	end
	while alive() and not tapped do
		if options.AutoClose and clock - openedAt >= LEAP + HOLD + final.Extra then
			break
		end
		RunService.RenderStepped:Wait()
	end
	if not alive() then
		cleanUp()
		return false
	end
	-- Curtain down over the stage, back to the zoo and its menu behind it, and curtain up.
	stage.BackgroundColor3 = scene.Back.BackgroundColor3
	TweenService:Create(stage, TweenInfo.new(0.1), { BackgroundTransparency = 0 }):Play()
	TweenService:Create(fit, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = fit.Scale * 0.5 }):Play()
	task.wait(0.16)
	content.Visible = false
	stepConn:Disconnect()
	scene:Hide()
	for _ = 1, SWAP_FRAMES do
		RunService.RenderStepped:Wait()
	end
	if not alive() then
		cleanUp()
		return false
	end
	TweenService:Create(stage, TweenInfo.new(0.16), { BackgroundTransparency = 1 }):Play()
	task.wait(0.16)
	cleanUp()
	return true
end

return GachaReveal
