--!strict
-- The gacha's mystery crate (Cam, 23 Dec): a blocky wooden animal crate with honey-gold corners
-- and a paw print. The reel's cards and the big opening (GachaReveal) use this same model. It's
-- built from plain parts, so there's nothing to import into Studio.

local Crate = {}

export type Piece = { Part: BasePart, At: CFrame }

local LIGHT, MID, DARK = Color3.fromRGB(232, 182, 120), Color3.fromRGB(216, 162, 100), Color3.fromRGB(150, 98, 60)
local BOARD = Color3.fromRGB(122, 78, 48)
local GOLD = Color3.fromRGB(255, 204, 84)
local PAW = Color3.fromRGB(255, 246, 220)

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
	local function add(size: Vector3, at: CFrame, color: Color3)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Size = size
		part.CFrame = at
		part.Color = color
		part.Parent = parent
		table.insert(pieces, { Part = part, At = at })
	end
	for side = 0, 3 do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		for row = -1, 1 do
			add(Vector3.new(4.2, 1.08, 0.35), turn * CFrame.new(0, row * 1.48, -2.2), if row == 0 then MID else LIGHT)
		end
		add(Vector3.new(0.85, 4, 0.85), turn * CFrame.new(2.2, 0, -2.2), DARK)
		for _, y in { -2.15, 2.15 } do
			add(Vector3.new(1.05, 0.75, 1.05), turn * CFrame.new(2.2, y, -2.2), GOLD)
		end
	end
	for i = -1, 1 do
		add(Vector3.new(1.16, 0.4, 4.6), CFrame.new(i * 1.48, 2.42, 0), if i == 0 then MID else LIGHT)
	end
	add(Vector3.new(2.6, 2.25, 0.22), CFrame.new(0, 0, -2.45), BOARD)
	for _, b in PAW_BLOCKS do
		add(Vector3.new(b[3] * PIXEL, b[4] * PIXEL, 0.2), CFrame.new(b[1] * PIXEL, (b[2] - 0.4) * PIXEL, -2.62), PAW)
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
