--!strict
-- Little wooden signs built from blocks: a post with a round-topped board, like the plaque on
-- a cottage gate. Each enclosure has one on its path side (its prompts live on the board),
-- and each field for sale has one too. Text is on a SurfaceGui on the board's face.

local WoodSign = {}

local WOOD = Color3.fromRGB(192, 133, 73) -- plank_d
local WOOD_DARK = Color3.fromRGB(138, 90, 51) -- plank_gap
local FACE = Color3.fromRGB(246, 226, 185)
local TEXT = Color3.fromRGB(92, 64, 51)
local LEAF = Color3.fromRGB(102, 184, 90)
local LEAF_DARK = Color3.fromRGB(79, 159, 74)

local BOARD_HEIGHT = 3.8 -- studs from the ground to the middle of the board

local function block(model: Model, name: string, size: Vector3, offset: CFrame, color: Color3, root: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = true
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = color
	part.Size = size
	part.CFrame = root * offset
	part.Parent = model
	return part
end

-- A sign standing on the ground at `at`, its face looking along `facing`. Returns the model
-- and its board (put ProximityPrompts on the board). mounted: the board hangs on the front of an
-- enclosure's fence, with its post standing in the fence line behind it.
function WoodSign.Build(at: Vector3, facing: Vector3, title: string, subtitle: string?, wide: boolean?, mounted: boolean?): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "WoodSign"
	local root = CFrame.lookAt(at, at + Vector3.new(facing.X, 0, facing.Z))
	local w = if wide then 5.4 else 4
	-- Post, with a little foot block (no foot in a fence).
	block(model, "Post", Vector3.new(0.7, BOARD_HEIGHT, 0.7), CFrame.new(0, BOARD_HEIGHT / 2, if mounted then 0.7 else 0.15), WOOD_DARK, root)
	if not mounted then
		block(model, "Foot", Vector3.new(1.1, 0.4, 1.1), CFrame.new(0, 0.2, 0.15), WOOD_DARK, root)
	end
	-- The board: stacked blocks that step in at the top and bottom, so it reads as round.
	local y = BOARD_HEIGHT
	local board = block(model, "Board", Vector3.new(w, 1.9, 0.5), CFrame.new(0, y, 0), WOOD, root)
	block(model, "BoardTop", Vector3.new(w - 0.9, 0.45, 0.5), CFrame.new(0, y + 1.17, 0), WOOD, root)
	block(model, "BoardCrown", Vector3.new(w - 2, 0.35, 0.5), CFrame.new(0, y + 1.57, 0), WOOD, root)
	block(model, "BoardBottom", Vector3.new(w - 0.9, 0.45, 0.5), CFrame.new(0, y - 1.17, 0), WOOD, root)
	-- A painted face on each side, a touch proud of the wood, so it reads from both ways.
	local face = block(model, "Face", Vector3.new(w - 0.6, 2.3, 0.12), CFrame.new(0, y + 0.05, -0.3), FACE, root)
	local back = block(model, "BackFace", Vector3.new(w - 0.6, 2.3, 0.12), CFrame.new(0, y + 0.05, 0.3) * CFrame.Angles(0, math.pi, 0), FACE, root)
	-- A sprig of leaves on top for charm.
	block(model, "Leaf1", Vector3.new(0.6, 0.6, 0.6), CFrame.new(-w / 2 + 0.9, y + 1.95, 0) * CFrame.Angles(0, 0, math.rad(20)), LEAF, root)
	block(model, "Leaf2", Vector3.new(0.45, 0.45, 0.45), CFrame.new(-w / 2 + 1.45, y + 1.85, 0.05) * CFrame.Angles(0, 0, math.rad(-15)), LEAF_DARK, root)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Text"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.3
	gui.MaxDistance = 140
	gui.Parent = face
	-- (The back face gets a copy of the text below.)
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromScale(0.05, 0.06)
	titleLabel.Size = UDim2.fromScale(0.9, 0.5)
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = TEXT
	titleLabel.Parent = gui
	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "Subtitle"
	subLabel.BackgroundTransparency = 1
	subLabel.Position = UDim2.fromScale(0.08, 0.58)
	subLabel.Size = UDim2.fromScale(0.84, 0.34)
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextScaled = true
	subLabel.TextColor3 = TEXT:Lerp(FACE, 0.25)
	subLabel.Parent = gui
	local backGui = gui:Clone()
	backGui.Parent = back
	WoodSign.SetText(model, title, subtitle)

	-- Prompts sit on an invisible point a bit in front of the board, at chest height.
	board.CanQuery = true
	model.PrimaryPart = board
	return model, board
end

function WoodSign.SetText(model: Model, title: string, subtitle: string?)
	for _, name in { "Face", "BackFace" } do
		local face = model:FindFirstChild(name)
		local gui = face and face:FindFirstChild("Text")
		if not gui then
			continue
		end
		local titleLabel = gui:FindFirstChild("Title") :: TextLabel
		local subLabel = gui:FindFirstChild("Subtitle") :: TextLabel
		titleLabel.Text = title
		subLabel.Text = subtitle or ""
		subLabel.Visible = subtitle ~= nil and subtitle ~= ""
		titleLabel.Size = if subLabel.Visible then UDim2.fromScale(0.9, 0.5) else UDim2.fromScale(0.9, 0.86)
	end
end

return WoodSign
