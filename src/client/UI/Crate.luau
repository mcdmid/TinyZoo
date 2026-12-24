--!strict
-- The gacha's mystery crate (Cam, 23 Dec): a blocky wooden animal crate with honey-gold corners
-- and a paw print. The reel's cards and the big opening (GachaReveal) use this same model. It's
-- built from plain parts, so there's nothing to import into Studio.

local Crate = {}

export type Piece = { Part: BasePart, At: CFrame, Coat: string }

local LIGHT, MID, DARK = Color3.fromRGB(232, 182, 120), Color3.fromRGB(216, 162, 100), Color3.fromRGB(150, 98, 60)
local BOARD = Color3.fromRGB(122, 78, 48)
local GOLD = Color3.fromRGB(255, 204, 84)
local PAW = Color3.fromRGB(255, 246, 220)

-- The crate's colours for each rarity (Cam, 24 Dec), Common to Legendary. On the reel they're all
-- plain wood, which is also Common; the big opening paints the rest as the rarity climbs.
export type Coat = { Light: Color3, Mid: Color3, Dark: Color3, Board: Color3, Gold: Color3, Paw: Color3 }
local rgb = Color3.fromRGB
Crate.Coats = {
	{ Light = LIGHT, Mid = MID, Dark = DARK, Board = BOARD, Gold = GOLD, Paw = PAW },
	{ Light = rgb(140, 218, 104), Mid = rgb(112, 196, 82), Dark = rgb(58, 132, 58), Board = rgb(40, 98, 50), Gold = GOLD, Paw = PAW },
	{ Light = rgb(108, 182, 255), Mid = rgb(78, 156, 244), Dark = rgb(42, 92, 184), Board = rgb(30, 66, 140), Gold = GOLD, Paw = PAW },
	{ Light = rgb(200, 128, 255), Mid = rgb(174, 96, 242), Dark = rgb(104, 50, 170), Board = rgb(76, 34, 130), Gold = GOLD, Paw = PAW },
	{ Light = rgb(255, 214, 74), Mid = rgb(255, 192, 38), Dark = rgb(222, 128, 16), Board = rgb(170, 84, 14), Gold = rgb(255, 248, 214), Paw = rgb(255, 250, 226) },
} :: { Coat }

-- Where to look at it from: the front (-Z), a little to the side and above.
Crate.LookFrom = Vector3.new(0.42, 0.3, -1).Unit
-- Light leaking between the planks while it's just sitting on the reel.
Crate.Glow = Color3.fromRGB(255, 240, 176)

-- The paw, as blocks { x, y, width, height } on a grid of 0.25 studs from the board's middle.
local PIXEL = 0.25
local PAW_BLOCKS = {
	{ -1.3, 3, 1.7, 2.2 }, { 1.3, 3, 1.7, 2.2 }, -- middle toes
	{ -3.7, 1.5, 1.7, 2.2 }, { 3.7, 1.5, 1.7, 2.2 }, -- outer toes
	{ 0, 0.3, 3, 0.9 }, { 0, -0.6, 4.8, 0.9 }, { 0, -1.65, 6.2, 1.2 }, -- the pad, rounding out...
	{ -1.75, -2.6, 2.7, 0.7 }, { 1.75, -2.6, 2.7, 0.7 }, -- ...to two soft lobes
}

-- Builds one about 5.4 studs wide, centred on the origin. Returns its pieces, and the glowing
-- block inside that shows through the gaps.
function Crate.Build(parent: Instance): ({ Piece }, BasePart)
	local pieces: { Piece } = {}
	local function add(size: Vector3, at: CFrame, coat: string)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Size = size
		part.CFrame = at
		part.Color = (Crate.Coats[1] :: any)[coat]
		part.Parent = parent
		table.insert(pieces, { Part = part, At = at, Coat = coat })
	end
	for side = 0, 3 do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		for row = -1, 1 do
			add(Vector3.new(4.2, 1.08, 0.35), turn * CFrame.new(0, row * 1.48, -2.2), if row == 0 then "Mid" else "Light")
		end
		add(Vector3.new(0.85, 4, 0.85), turn * CFrame.new(2.2, 0, -2.2), "Dark")
		for _, y in { -2.15, 2.15 } do
			add(Vector3.new(1.05, 0.75, 1.05), turn * CFrame.new(2.2, y, -2.2), "Gold")
		end
	end
	for i = -1, 1 do
		add(Vector3.new(1.16, 0.4, 4.6), CFrame.new(i * 1.48, 2.42, 0), if i == 0 then "Mid" else "Light")
	end
	add(Vector3.new(2.6, 2.25, 0.22), CFrame.new(0, 0, -2.45), "Board")
	for _, b in PAW_BLOCKS do
		add(Vector3.new(b[3] * PIXEL, b[4] * PIXEL, 0.2), CFrame.new(b[1] * PIXEL, (b[2] - 0.4) * PIXEL, -2.62), "Paw")
	end
	local glow = Instance.new("Part")
	glow.Name = "Glow"
	glow.Anchored = true
	glow.Material = Enum.Material.Neon
	glow.Size = Vector3.new(4.04, 4.4, 4.04)
	glow.Color = Crate.Glow
	glow.Parent = parent
	return pieces, glow
end

-- Turns a crate from one rarity's colours to another's: k = 0 to 1 of the way there.
function Crate.Paint(pieces: { Piece }, from: number, to: number, k: number)
	local a, b = Crate.Coats[from] :: any, Crate.Coats[to] :: any
	for _, piece in pieces do
		piece.Part.Color = (a[piece.Coat] :: Color3):Lerp(b[piece.Coat], k)
	end
end

-- The light every crate and revealed animal is shown in.
function Crate.Light(view: ViewportFrame)
	view.Ambient = Color3.fromRGB(190, 190, 190)
	view.LightColor = Color3.fromRGB(255, 250, 240)
	view.LightDirection = Vector3.new(-0.6, -1, 0.8)
end

-- A still crate filling a card. Nothing in it moves, so Roblox draws it once and reuses the
-- picture while the card slides about.
function Crate.View(parent: GuiObject): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = "Crate"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	Crate.Light(view)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 22
	camera.CFrame = CFrame.lookAt(Crate.LookFrom * 22.5, Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	Crate.Build(view)
	view.Parent = parent
	return view
end

return Crate
