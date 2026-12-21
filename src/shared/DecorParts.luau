--!strict
-- Which meshes make up a zoo decoration and where each sits, from the ground under its middle
-- (before turning): the main mesh, extras like the fountain's water, and a moving part like a
-- swing's seat (DecorSet Move). Used by the game, the build ghost, the menu pictures and zoo cards.

local ZooLand = require(script.Parent:WaitForChild("ZooLand"))

local DecorParts = {}

export type Entry = { Template: BasePart, Name: string, At: CFrame, Kind: string } -- Kind: Main, Extra, Move

function DecorParts.List(info: ZooLand.DecorInfo, find: (string) -> BasePart?): { Entry }
	local out: { Entry } = {}
	local function add(name: string, kind: string, offset: Vector3?)
		local template = find(name)
		if template then
			table.insert(out, { Template = template, Name = name, Kind = kind, At = CFrame.new(offset or Vector3.new(0, template.Size.Y / 2, 0)) })
		end
	end
	-- Extra parts only go with the old WorldKit model: a newer Mesh has them built in.
	local mesh = if info.Mesh and find(info.Mesh) then info.Mesh else nil
	add(mesh or info.Id, "Main")
	if not mesh then
		for _, extra in info.Extra or {} do
			add(extra, "Extra")
		end
	end
	if info.Move then
		add(info.Move.Mesh, "Move", info.Move.Offset)
	end
	return out
end

return DecorParts
