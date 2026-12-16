--!strict
-- Building blocks for the island look (Cam, 16 Dec: "love the island, do that for our zoo
-- as well"), shared by Zoo Island (HubService) and the zoo's own coast (LandService):
-- sea, sandy beaches, palm trees, a striped lighthouse, a round departures hut, string
-- lights and little decor pieces. Decor uses the Blender meshes (Assets.Decor, Dec_*) when
-- they're imported and simple block stand-ins when they aren't.

local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))

local IslandKit = {}

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

IslandKit.Colors = {
	Sea = rgb("6ec8eb"),
	SeaDeep = rgb("56b4e0"),
	Shallow = rgb("9fdcf2"),
	Foam = rgb("e8f7fb"),
	Sand = rgb("f6e2ac"),
	SandDark = rgb("ead08f"),
	Grass = rgb("84c864"),
	Cobble = rgb("e2aa78"),
	Cream = rgb("fff4e0"),
	Wood = rgb("b9824f"),
	WoodDark = rgb("8f6040"),
	Leaf = rgb("6fbf62"),
	Coral = rgb("ff9a7a"),
	CoralDark = rgb("e97c5e"),
	White = rgb("ffffff"),
	Sun = rgb("ffd65c"),
	Sky = rgb("9fd0f5"),
	Flowers = { rgb("ff8fb1"), rgb("ffe066"), rgb("ffffff"), rgb("9cc4ff") },
	Bulbs = { rgb("ffe27a"), rgb("ff9ec0"), rgb("9fd8ff"), rgb("b8f0a0") },
}
local C = IslandKit.Colors

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's axis pointing up

function IslandKit.Part(parent: Instance, size: Vector3, cf: CFrame, colour: Color3, shape: Enum.PartType?, collide: boolean?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanTouch = false
	p.CanQuery = collide == true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = colour
	p.Parent = parent
	return p
end
local part = IslandKit.Part

-- A flat round disc whose top is at `top`.
function IslandKit.Disc(parent: Instance, centre: Vector3, radius: number, top: number, thick: number, colour: Color3, collide: boolean?): Part
	return part(parent, Vector3.new(thick, radius * 2, radius * 2), CFrame.new(centre.X, top - thick / 2, centre.Z) * UPRIGHT, colour, Enum.PartType.Cylinder, collide)
end

-- A Blender decor mesh (e.g. "Dec_PalmTree") standing on the ground, or nil if not imported.
function IslandKit.Mesh(parent: Instance, name: string, at: Vector3, yaw: number, collide: boolean?): BasePart?
	local source = AssetLibrary.Find(name)
	if not source then
		return nil
	end
	local p = source:Clone()
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CFrame = CFrame.new(at.X, at.Y + p.Size.Y / 2, at.Z) * CFrame.Angles(0, yaw, 0)
	p.Parent = parent
	return p
end

-- A palm tree (the decor mesh, or a stack of blocks with leaves).
function IslandKit.Palm(parent: Instance, at: Vector3, yaw: number, scale: number?)
	local s = scale or 1
	local mesh = IslandKit.Mesh(parent, "Dec_PalmTree", at, yaw)
	if mesh then
		if s ~= 1 then
			local base = mesh.CFrame.Position - Vector3.new(0, mesh.Size.Y / 2, 0)
			mesh.Size *= s
			mesh.CFrame = CFrame.new(base + Vector3.new(0, mesh.Size.Y / 2, 0)) * CFrame.Angles(0, yaw, 0)
		end
		return
	end
	local lean = if math.sin(yaw) > 0 then 1 else -1
	for i = 0, 5 do
		part(parent, Vector3.new(1.4, 2, 1.4) * s, CFrame.new(at + Vector3.new(i * lean * 0.3, 1 + i * 2, 0) * s), if i % 2 == 0 then C.Wood else C.WoodDark)
	end
	local top = at + Vector3.new(6 * lean * 0.3, 13, 0) * s
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2 + yaw
		part(parent, Vector3.new(7, 0.6, 2.2) * s, CFrame.new(top) * CFrame.Angles(0, a, math.rad(-18)) * CFrame.new(3.2 * s, -0.6 * s, 0), C.Leaf)
	end
end

-- A red-and-white striped lighthouse with a glowing lamp room and a coral cap.
function IslandKit.Lighthouse(parent: Instance, at: Vector3)
	local h = 0
	for i = 0, 5 do
		local r = 4.4 - i * 0.25
		part(parent, Vector3.new(4, r * 2, r * 2), CFrame.new(at + Vector3.new(0, h + 2, 0)) * UPRIGHT, if i % 2 == 0 then C.White else C.Coral, Enum.PartType.Cylinder, true)
		h += 4
	end
	part(parent, Vector3.new(0.6, 7.6, 7.6), CFrame.new(at + Vector3.new(0, h + 0.3, 0)) * UPRIGHT, C.WoodDark, Enum.PartType.Cylinder)
	local lamp = part(parent, Vector3.new(3, 5, 5), CFrame.new(at + Vector3.new(0, h + 2.1, 0)) * UPRIGHT, C.Sun, Enum.PartType.Cylinder)
	lamp.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = C.Sun
	light.Range = 24
	light.Brightness = 1.5
	light.Parent = lamp
	for k = 0, 2 do
		local r = 3.2 - k * 1
		part(parent, Vector3.new(1, r * 2, r * 2), CFrame.new(at + Vector3.new(0, h + 4.1 + k, 0)) * UPRIGHT, if k % 2 == 0 then C.CoralDark else C.Coral, Enum.PartType.Cylinder)
	end
end

-- The round departures hut: cream walls, a stepped coral roof and a striped windsock.
function IslandKit.Hut(parent: Instance, at: Vector3, signText: string?)
	part(parent, Vector3.new(7, 12, 12), CFrame.new(at + Vector3.new(0, 3.5, 0)) * UPRIGHT, C.Cream, Enum.PartType.Cylinder, true)
	-- door and windows
	part(parent, Vector3.new(3, 5, 0.4), CFrame.new(at + Vector3.new(0, 2.5, 6)), C.WoodDark)
	for _, side in { -1, 1 } do
		part(parent, Vector3.new(0.4, 2, 2), CFrame.new(at + Vector3.new(side * 6, 4.4, 0)), C.Sky)
	end
	for k = 0, 4 do
		local r = 7.6 - k * 1.5
		part(parent, Vector3.new(1.3, r * 2, r * 2), CFrame.new(at + Vector3.new(0, 7.6 + k * 1.2, 0)) * UPRIGHT, if k % 2 == 0 then C.Coral else C.CoralDark, Enum.PartType.Cylinder, k == 0)
	end
	part(parent, Vector3.new(1, 1, 1), CFrame.new(at + Vector3.new(0, 14, 0)), C.Sun, Enum.PartType.Ball)
	-- windsock
	part(parent, Vector3.new(0.4, 16, 0.4), CFrame.new(at + Vector3.new(5, 8, -5)), C.WoodDark)
	for i = 0, 3 do
		part(parent, Vector3.new(1.2, 1.4 - i * 0.2, 1.4 - i * 0.2), CFrame.new(at + Vector3.new(5.8 + i * 1.2, 15.4 - i * 0.15, -5)), if i % 2 == 0 then C.Coral else C.White)
	end
	if signText then
		local board = part(parent, Vector3.new(9, 2.2, 0.4), CFrame.new(at + Vector3.new(0, 6.3, 6.3)), C.Cream)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(110, 82, 60)
		label.Text = signText
		label.Parent = gui
		gui.Parent = board
	end
end

-- Two posts with a sagging line of coloured bulbs between a and b.
function IslandKit.StringLights(parent: Instance, a: Vector3, b: Vector3, height: number?)
	local h = height or 9
	for _, p in { a, b } do
		part(parent, Vector3.new(0.8, h, 0.8), CFrame.new(p + Vector3.new(0, h / 2, 0)), C.Wood, nil, true)
	end
	local n = math.max(6, math.floor((b - a).Magnitude / 1.6))
	for i = 1, n - 1 do
		local t = i / n
		local p = a:Lerp(b, t) + Vector3.new(0, h - 0.4 - math.sin(t * math.pi) * 2, 0)
		local bulb = part(parent, Vector3.new(0.6, 0.8, 0.6), CFrame.new(p), C.Bulbs[i % #C.Bulbs + 1], Enum.PartType.Ball)
		bulb.Material = Enum.Material.Neon
		bulb.CastShadow = false
	end
end

-- A decor mesh if imported, otherwise nothing (purely for looks).
function IslandKit.Decor(parent: Instance, name: string, at: Vector3, yaw: number)
	IslandKit.Mesh(parent, name, at, yaw)
end

-- Tiny flowers dotted in the grass.
function IslandKit.Flower(parent: Instance, at: Vector3, rng: Random)
	local f = part(parent, Vector3.new(0.8, 0.5, 0.8), CFrame.new(at + Vector3.new(0, 0.25, 0)), C.Flowers[rng:NextInteger(1, #C.Flowers)])
	f.CastShadow = false
end

return IslandKit
