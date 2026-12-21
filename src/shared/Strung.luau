--!strict
-- Bunting and string lights (Cam, 21 Dec: "choose the starting post position, and the end post
-- position"). A strung decoration is two posts with a drooping line between them, made of short
-- pieces that each hold one flag or bulb, so it can be any length. DecorSet's Span says which
-- meshes to use (blender/kit/zoo_more.py builds them); ZooLand.CheckSpan has the rules.
-- Used by the game, the build ghost and zoo cards.

local ZooLand = require(script.Parent:WaitForChild("ZooLand"))

local Strung = {}

local VOXEL = 5 / 16

local function place(parent: Instance, template: BasePart?, cframe: CFrame, size: Vector3?, plain: Vector3, name: string): BasePart
	local part: BasePart
	if template then
		part = template:Clone()
	else
		part = Instance.new("Part") -- mesh not imported yet: a plain block instead
		part.Size = plain
		part.Color = Color3.fromRGB(192, 133, 73)
		part.Material = Enum.Material.SmoothPlastic
	end
	part.Name = name
	if size then
		part.Size = size
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true -- so move mode can pick it up
	part.CFrame = cframe
	part.Parent = parent
	return part
end

local function addPost(model: Model, span: ZooLand.DecorSpan, at: Vector3, find: (string) -> BasePart?)
	local template = find(span.Post)
	local height = if template then template.Size.Y else span.Height
	place(model, template, CFrame.new(at.X, at.Y + height / 2, at.Z), nil, Vector3.new(0.625, span.Height, 0.625), "Post")
end

-- Just the first post (the ghost before the start is chosen). at: on the ground.
function Strung.Post(span: ZooLand.DecorSpan, at: Vector3, find: (string) -> BasePart?): Model
	local model = Instance.new("Model")
	addPost(model, span, at, find)
	model.WorldPivot = CFrame.new(at)
	return model
end

-- Both posts and everything strung between them. a, b: on the ground.
function Strung.Build(span: ZooLand.DecorSpan, a: Vector3, b: Vector3, find: (string) -> BasePart?): Model
	local model = Strung.Post(span, a, find)
	addPost(model, span, b, find)
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	if flat.Magnitude < 1 then
		return model
	end
	-- The line runs between the posts' inside faces and droops more the longer it is, up to a
	-- limit that keeps it over people's heads.
	local along = flat.Unit
	local from = a + along * VOXEL
	local length = flat.Magnitude - VOXEL * 2
	local sag = math.min(span.Sag, length * 0.13)
	local count = math.max(1, math.floor(length / span.Width + 0.5))
	local function point(i: number): Vector3
		local t = i / count
		return from + along * (length * t) + Vector3.new(0, span.Height - sag * math.sin(math.pi * t), 0)
	end
	for i = 1, count do
		local p, q = point(i - 1), point(i)
		local right = (q - p).Unit
		local back = right:Cross(Vector3.yAxis).Unit
		local up = back:Cross(right)
		local template = find(span.Pieces[(i - 1) % #span.Pieces + 1])
		local size = if template then template.Size else Vector3.new(span.Width, VOXEL, VOXEL)
		-- The piece's line is its top row of voxels, so hang it from there.
		local middle = (p + q) / 2 - up * (size.Y / 2 - VOXEL / 2)
		place(model, template, CFrame.fromMatrix(middle, right, up, back), Vector3.new((q - p).Magnitude + 0.04, size.Y, size.Z), size, "Line")
	end
	return model
end

return Strung
