--!strict
-- Build mode on the zoo's land (Cam, 16 Dec round 4): one placer for everything that goes on
-- the grass, each with its own snapping (src/shared/ZooLand.luau has the rules):
--   * Paths: 5-stud tiles. Click (or tap) to lay one; hold the mouse and drag to lay a line.
--     The ✋ button switches to taking tiles up.
--   * Enclosures: 5 x 5 tiles on the same grid. Turn chooses which side the sign faces.
--   * Buildings (toilets, stalls...): on a grid half that size, and fine on top of paths.
--   * Decor (trees, benches, lamps...): anywhere on the grass, turned in 45 degree steps.
--     Bunting and string lights take two clicks: the first post, then the second, 2 to 7
--     squares away (Cam, 21 Dec).
-- A see-through ghost follows the mouse (or your finger), green when it fits, red when it
-- doesn't. Phones: tap a spot, then the big Place button (paths go down as you tap).
-- With no item picked it's move mode: tap an enclosure (on bought land), building or decoration
-- to pick it up, then put it down somewhere else for free, or sell it for its coins back.
-- The server makes the real checks (AmenityService, ZooBuildService); this is only the preview.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Amenities = require(Shared:WaitForChild("Amenities"))
local AmenityModels = require(Shared:WaitForChild("AmenityModels"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local DecorParts = require(Shared:WaitForChild("DecorParts"))
local Strung = require(Shared:WaitForChild("Strung"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local amenityRemote = remotes:WaitForChild("Amenities") :: RemoteFunction
local buildRemote = remotes:WaitForChild("ZooBuild") :: RemoteFunction

local ZooPlacer = {}

export type Tool = {
	Kind: string, -- "Path", "Enclosure", "Amenity", "Decor"
	Id: string?, -- pen id, amenity kind or decor id
	-- Moving something already placed (free): which one. Amenities by their old corner,
	-- decor by index, enclosures by plot number.
	Move: { X: number?, Z: number?, Index: number?, Plot: number? }?,
	Erase: boolean?, -- path tool: start in dig-up mode (Build > Paths > Dig up)
}

local GOOD = Color3.fromRGB(120, 230, 120)
local BAD = Color3.fromRGB(240, 90, 90)
local GROUND = ZooLand.Ground
local CELL = ZooLand.Cell
local PATH_COLOR = Color3.fromRGB(226, 150, 82)

type Spot = { X: number, Z: number, Ok: boolean, Reason: string? }

type State = {
	Tool: Tool?,
	LastTool: Tool?,
	Erase: boolean, -- path tool: taking tiles up
	Turn: number, -- quarter turns (enclosures, buildings) or degrees (decor)
	Ghost: Instance?,
	Highlight: Highlight,
	Gui: ScreenGui,
	Title: TextLabel,
	Hint: TextLabel,
	ModeButton: TextButton,
	PlaceButton: TextButton,
	SellButton: TextButton,
	RotateButton: TextButton,
	Conns: { RBXScriptConnection },
	Spot: Spot?,
	From: Vector3?, -- bunting and string lights: the first post, once it's chosen
	SpanKey: string?, -- what the ghost of one shows now, so it's only rebuilt when that changes
	Hover: Model?,
	TouchPos: Vector2?,
	Busy: boolean,
	Painting: boolean,
	LastCell: { number }?,
	Queue: { { number } },
	Pending: { [string]: boolean }, -- path cells sent but not yet confirmed
	Cache: ZooLand.State?,
	CacheAt: number,
}

local state: State? = nil

-- The zoo's land as the client sees it ------------------------------------------------------

local function plotsRoot(): Instance?
	return Workspace:FindFirstChild("ZooPlots")
end

local function readState(): ZooLand.State
	local root = plotsRoot()
	local paths, styles, turns = ZooLand.DecodePaths(if root then root:GetAttribute("Paths") :: string? else nil)
	local plots = ZooLand.DecodePlots(if root then root:GetAttribute("Placed") :: string? else nil)
	local amenities: { Amenities.Item } = {}
	local amenityFolder = Workspace:FindFirstChild("Amenities")
	for _, model in (if amenityFolder then amenityFolder:GetChildren() else {}) do
		local k, x, z, t = model:GetAttribute("K"), model:GetAttribute("X"), model:GetAttribute("Z"), model:GetAttribute("T")
		if type(k) == "string" and type(x) == "number" and type(z) == "number" and type(t) == "number" then
			table.insert(amenities, { K = k, X = x, Z = z, T = t })
		end
	end
	local decor: { ZooLand.DecorItem } = {}
	local decorFolder = Workspace:FindFirstChild("ZooDecor")
	for _, model in (if decorFolder then decorFolder:GetChildren() else {}) do
		local i, p, x, z, r = model:GetAttribute("I"), model:GetAttribute("P"), model:GetAttribute("X"), model:GetAttribute("Z"), model:GetAttribute("R")
		if type(i) == "number" and type(p) == "string" and type(x) == "number" and type(z) == "number" and type(r) == "number" then
			decor[i] = { P = p, X = x, Z = z, R = r, X2 = model:GetAttribute("X2") :: number?, Z2 = model:GetAttribute("Z2") :: number? }
		end
	end
	return {
		Owned = ZooAreas.Owned(Players.LocalPlayer:GetAttribute("Areas") :: string?),
		Paths = paths,
		PathStyles = styles,
		PathTurns = turns,
		Plots = plots,
		Amenities = amenities,
		Decor = decor,
	}
end

local function landState(s: State): ZooLand.State
	local now = os.clock()
	if not s.Cache or now - s.CacheAt > 0.25 then
		s.Cache = readState()
		s.CacheAt = now
	end
	local land = s.Cache :: ZooLand.State
	for k in s.Pending do
		land.Paths[k] = true
	end
	return land
end

-- Ghosts ----------------------------------------------------------------------------------------

local function seeThrough(model: Instance)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if part.Name ~= "Root" then
				part.Transparency = math.max(part.Transparency, 0.35)
			end
		end
	end
end

local function ghostPart(parent: Instance, size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Transparency = transparency
	part.Parent = parent
	return part
end

-- An enclosure's outline: lawn, a low fence and the sign post (pivot = middle of the plot).
local function enclosureGhost(): Model
	local model = Instance.new("Model")
	local size = ZooPlots.Size
	local half = size / 2
	local base = ghostPart(model, Vector3.new(size, 0.3, size), CFrame.new(0, 0.15, 0), Color3.fromRGB(150, 215, 120), 0.4)
	model.PrimaryPart = base
	for _, side in { { Vector3.new(size, 2.2, 0.5), Vector3.new(0, 1.1, half) }, { Vector3.new(size, 2.2, 0.5), Vector3.new(0, 1.1, -half) },
		{ Vector3.new(0.5, 2.2, size), Vector3.new(half, 1.1, 0) }, { Vector3.new(0.5, 2.2, size), Vector3.new(-half, 1.1, 0) } } do
		ghostPart(model, side[1], CFrame.new(side[2]), Color3.fromRGB(255, 248, 231), 0.3)
	end
	-- The sign, on the side visitors will look in from (PlotService puts it here too).
	ghostPart(model, Vector3.new(0.6, 4, 0.6), CFrame.new(half - 0.6, 2, 7.5), Color3.fromRGB(192, 133, 73), 0.2)
	ghostPart(model, Vector3.new(0.4, 2.4, 3.6), CFrame.new(half + 0.05, 3.8, 7.5), Color3.fromRGB(192, 133, 73), 0.2)
	model.WorldPivot = CFrame.new()
	return model
end

local function find(name: string): BasePart?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local source = assets and assets:FindFirstChild(name, true)
	return if source and source:IsA("BasePart") then source else nil
end

local function decorGhost(info: ZooLand.DecorInfo): Model?
	local model = Instance.new("Model")
	for _, entry in DecorParts.List(info, find) do
		local part = entry.Template:Clone()
		part.CFrame = entry.At
		part.Parent = model
	end
	if not model:FindFirstChildWhichIsA("BasePart") then
		-- Assets not loaded: a simple marker instead.
		ghostPart(model, Vector3.new(info.Radius, 3, info.Radius), CFrame.new(0, 1.5, 0), GOOD, 0.4)
	end
	model.WorldPivot = CFrame.new()
	seeThrough(model)
	return model
end

-- The two-post kind of decoration this tool places (bunting, string lights), if it is one.
local function spanOf(tool: Tool?): ZooLand.DecorSpan?
	local info = if tool and tool.Kind == "Decor" then ZooLand.DecorById[tool.Id :: string] else nil
	return if info then info.Span else nil
end

local function makeGhost(tool: Tool): Instance?
	if tool.Kind == "Amenity" then
		local model = AmenityModels.Build(tool.Id :: string)
		if model then
			seeThrough(model)
		end
		return model
	elseif tool.Kind == "Enclosure" then
		return enclosureGhost()
	elseif tool.Kind == "Decor" then
		local info = ZooLand.DecorById[tool.Id :: string]
		return if info then decorGhost(info) else nil
	elseif tool.Kind == "Path" then
		local model = Instance.new("Model")
		ghostPart(model, Vector3.new(CELL - 0.2, 0.4, CELL - 0.2), CFrame.new(0, 0.2, 0), PATH_COLOR, 0.25)
		-- Three stripes show which way the bricks will run (they ran across the tiles' bricks
		-- until Cam spotted it, 18 Dec).
		for i = -1, 1 do
			ghostPart(model, Vector3.new(CELL - 1.2, 0.5, 0.35), CFrame.new(0, 0.25, i * 1.4), Color3.new(1, 1, 1), 0.2)
		end
		model.WorldPivot = CFrame.new()
		return model
	end
	return nil
end

-- Text ------------------------------------------------------------------------------------------

local function caption(button: TextButton, text: string, key: string)
	local label = button:FindFirstChild("Caption") :: TextLabel?
	if label then
		label.Text = if Theme.ShowKeys() then ("%s (%s)"):format(text, key) else text
	end
end

local function setTitle(s: State)
	local touch = Theme.IsTouch()
	local tool = s.Tool
	-- Paths turn too (Cam, 16 Dec): which way the bricks run.
	-- Bunting and string lights don't: their two posts say which way they run.
	local span = spanOf(tool)
	s.RotateButton.Visible = tool ~= nil and not (tool.Kind == "Path" and s.Erase) and span == nil
	s.PlaceButton.Visible = touch and tool ~= nil and tool.Kind ~= "Path"
	s.SellButton.Visible = tool ~= nil and tool.Move ~= nil and tool.Kind ~= "Enclosure"
	if not tool then
		s.Title.Text = "Move mode"
		s.Hint.Text = ("%s an enclosure, building or decoration to pick it up and move it"):format(Theme.Verb())
		s.ModeButton.Text = "✚"
		caption(s.ModeButton, "Place", "X")
		return
	end
	s.ModeButton.Text = "✋"
	caption(s.ModeButton, "Move", "X")
	if span then
		local info = ZooLand.DecorById[tool.Id :: string]
		s.Title.Text = if tool.Move then ("Moving: %s"):format(info.Name)
			else ("%s %s  ·  %s"):format(info.Icon, info.Name, if info.Price > 0 then Economy.Format(info.Price) .. " coins" else "free")
		local verb = if touch then "Tap a spot, then Place," else "Click"
		if s.From then
			s.Hint.Text = ("%s to put up the second post, %d to %d squares away"):format(verb, Config.ZooDecor.SpanMin, Config.ZooDecor.SpanMax)
			s.ModeButton.Text = "↩"
			caption(s.ModeButton, "Start again", "X")
		else
			s.Hint.Text = ("%s to put up the first post"):format(verb)
			if tool.Move then
				s.ModeButton.Text = "↩"
				caption(s.ModeButton, "Cancel", "X")
			end
		end
		return
	end
	if tool.Move then
		s.ModeButton.Text = "↩"
		caption(s.ModeButton, "Cancel", "X")
		local name = if tool.Kind == "Enclosure" then (PenCatalog.ById[tool.Id :: string] or { Name = "Enclosure" }).Name
			elseif tool.Kind == "Amenity" then Amenities.ById[tool.Id :: string].Name
			else ZooLand.DecorById[tool.Id :: string].Name
		s.Title.Text = ("Moving: %s"):format(name)
		s.Hint.Text = if tool.Kind == "Enclosure" then "Its animals and decor come along. Turn it so the sign faces your path"
			elseif touch then "Tap where it should go, then Place. Or sell it for its coins back"
			else "Click where it should go. Or sell it for its coins back"
		return
	end
	if tool.Kind == "Path" then
		if s.Erase then
			s.Title.Text = "🪏 Dig up paths"
			s.Hint.Text = if touch then "Tap a path tile to dig it back to grass (coins back)" else "Click or drag over path tiles to dig them back to grass (coins back)"
			s.ModeButton.Text = "✚"
			caption(s.ModeButton, "Lay paths", "X")
		else
			local style = ZooLand.PathStyleById[tool.Id or Config.Land.DefaultPathStyle]
			s.Title.Text = ("%s %s  ·  %s"):format(style.Icon, style.Name, if style.Price > 0 then Economy.Format(style.Price) .. " coins a tile" else "free")
			local dir = if s.Turn % 2 == 0 then "↔" else "↕"
			s.Hint.Text = if touch then ("Tap the grass to lay a tile. Turn ↻ to point the bricks %s"):format(dir)
				else ("Click, or hold and drag, to lay paths. R turns them (bricks run %s)"):format(dir)
			caption(s.ModeButton, "Take up", "X")
		end
	elseif tool.Kind == "Enclosure" then
		local pen = PenCatalog.ById[tool.Id :: string]
		s.Title.Text = ("%s  ·  %s coins"):format(if pen then pen.Name else "Enclosure", Economy.Format(if pen then pen.Cost else 0))
		s.Hint.Text = "Turn it so the sign faces your path. Visitors look in from a path beside it"
	elseif tool.Kind == "Amenity" then
		local kind = Amenities.ById[tool.Id :: string]
		s.Title.Text = ("%s %s  ·  %s coins"):format(kind.Icon, kind.Name, Economy.Format(kind.Price))
		s.Hint.Text = if touch then "Tap the grass or a path, then Place" else "Click the grass or a path to place it"
	elseif tool.Kind == "Decor" then
		local info = ZooLand.DecorById[tool.Id :: string]
		s.Title.Text = ("%s %s  ·  %s"):format(info.Icon, info.Name, if info.Price > 0 then Economy.Format(info.Price) .. " coins" else "free")
		s.Hint.Text = if touch then "Tap anywhere on the grass, then Place" else "Click anywhere on the grass to place it"
	end
end

-- The turn that starts a new building with its doors towards the player (Cam, 18 Dec). The
-- building meshes' doors are on the +Z side at turn 0, then -X, -Z, +X as they turn.
local function doorsToCamera(): number
	local look = Workspace.CurrentCamera.CFrame.LookVector
	if math.abs(look.X) > math.abs(look.Z) then
		return if look.X > 0 then 1 else 3
	end
	return if look.Z < 0 then 0 else 2
end

local function setTool(s: State, tool: Tool?)
	if s.Ghost then
		(s.Ghost :: Instance):Destroy()
		s.Ghost = nil
	end
	if s.Tool and not (s.Tool :: Tool).Move then
		s.LastTool = s.Tool
	end
	s.Tool = tool
	s.Spot = nil
	s.From = nil
	s.SpanKey = nil
	s.Erase = tool ~= nil and tool.Erase == true
	if tool then
		s.Ghost = makeGhost(tool)
		if not tool.Move and (tool.Kind == "Decor" or tool.Kind == "Enclosure" or tool.Kind == "Path") then
			s.Turn = 0
		elseif not tool.Move and tool.Kind == "Amenity" then
			s.Turn = doorsToCamera()
		end
	end
	s.Highlight.Adornee = s.Ghost
	setTitle(s)
end

-- Pointer -----------------------------------------------------------------------------------------

local function pointerGround(s: State): Vector3?
	local camera = Workspace.CurrentCamera
	local pos = s.TouchPos or UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(pos.X, pos.Y)
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	local t = (GROUND - ray.Origin.Y) / ray.Direction.Y
	return ray.Origin + ray.Direction * t
end

local function paint(s: State, ok: boolean)
	s.Highlight.FillColor = if ok then GOOD else BAD
	s.Highlight.OutlineColor = if ok then GOOD else BAD
	s.PlaceButton.BackgroundColor3 = if ok then Theme.Leaf else Theme.PanelDeep
end

-- Bunting and string lights: a post follows the pointer, then the whole string stretches from
-- the first post to it.
local function updateSpan(s: State, tool: Tool, span: ZooLand.DecorSpan)
	local p = pointerGround(s)
	if not p then
		if s.Ghost then
			(s.Ghost :: Instance).Parent = nil
		end
		s.Spot = nil
		return
	end
	local info = ZooLand.DecorById[tool.Id :: string]
	local land = landState(s)
	local skip = if tool.Move then tool.Move.Index else nil
	local x, z = ZooLand.SnapPost(p.X, p.Z)
	local from = s.From
	local ok, reason
	if from then
		ok, reason = ZooLand.CheckSpan(land, info, from.X, from.Z, x, z, skip)
	else
		ok, reason = ZooLand.CheckPost(land, x, z, skip)
	end
	s.Spot = { X = x, Z = z, Ok = ok, Reason = reason }
	local key = ("%g,%g"):format(x, z) .. (if from then (",%g,%g"):format(from.X, from.Z) else "")
	if key ~= s.SpanKey or not s.Ghost then
		s.SpanKey = key
		if s.Ghost then
			(s.Ghost :: Instance):Destroy()
		end
		local at = Vector3.new(x, GROUND, z)
		local ghost: Model
		if from then
			-- Pointing far away: only draw it a little past the longest it can be.
			local reach = (Config.ZooDecor.SpanMax + 2) * CELL
			local away = at - from
			ghost = Strung.Build(span, from, if away.Magnitude > reach then from + away.Unit * reach else at, find)
		else
			ghost = Strung.Post(span, at, find)
		end
		seeThrough(ghost)
		s.Ghost = ghost
		s.Highlight.Adornee = ghost
	end
	(s.Ghost :: Instance).Parent = Workspace.CurrentCamera
	paint(s, ok)
end

local function updateTool(s: State)
	local tool = s.Tool :: Tool
	local span = spanOf(tool)
	if span then
		updateSpan(s, tool, span)
		return
	end
	local ghost = s.Ghost
	local p = pointerGround(s)
	if not ghost or not p then
		if ghost then
			ghost.Parent = nil
		end
		s.Spot = nil
		return
	end
	local land = landState(s)
	local cframe: CFrame
	local spot: Spot
	if tool.Kind == "Path" then
		local cx, cz = ZooLand.CellOf(p.X, p.Z)
		local ok, reason
		if s.Erase then
			ok = land.Paths[ZooLand.Key(cx, cz)] == true
			reason = if ok then nil else "There's no path of yours there."
		else
			ok, reason = ZooLand.CheckPath(land, cx, cz, tool.Id, s.Turn % 4)
		end
		spot = { X = cx, Z = cz, Ok = ok, Reason = reason }
		cframe = CFrame.new(ZooLand.CellCentre(cx, cz)) * CFrame.Angles(0, math.rad(90 * (s.Turn % 4)), 0)
	elseif tool.Kind == "Enclosure" then
		local cx, cz = ZooLand.PlotCornerNear(p.X, p.Z)
		local ok, reason = ZooLand.CheckEnclosure(land, cx, cz, s.Turn, if tool.Move then tool.Move.Plot else nil)
		spot = { X = cx, Z = cz, Ok = ok, Reason = reason }
		cframe = CFrame.new(ZooLand.PlotCentre({ X = cx, Z = cz, T = s.Turn })) * CFrame.Angles(0, math.rad(90 * s.Turn), 0)
	elseif tool.Kind == "Amenity" then
		local kind = Amenities.ById[tool.Id :: string]
		local hx, hz = Amenities.CornerNear(kind, s.Turn, p.X, p.Z)
		local skip: number? = nil
		local move = tool.Move
		if move then
			for i, item in land.Amenities do
				if item.X == move.X and item.Z == move.Z then
					skip = i
				end
			end
		end
		local ok, reason = ZooLand.CheckAmenity(land, kind, hx, hz, s.Turn, skip)
		spot = { X = hx, Z = hz, Ok = ok, Reason = reason }
		cframe = Amenities.CFrame(kind, hx, hz, s.Turn, GROUND)
	else
		local info = ZooLand.DecorById[tool.Id :: string]
		local x, z = math.floor(p.X * 4 + 0.5) / 4, math.floor(p.Z * 4 + 0.5) / 4
		local ok, reason = ZooLand.CheckDecor(land, info, x, z, if tool.Move then tool.Move.Index else nil)
		spot = { X = x, Z = z, Ok = ok, Reason = reason }
		cframe = CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(s.Turn), 0)
	end
	s.Spot = spot
	if ghost:IsA("Model") then
		ghost:PivotTo(cframe)
	end
	ghost.Parent = Workspace.CurrentCamera
	paint(s, spot.Ok)
end

local function updateRemove(s: State)
	local hover: Model? = nil
	local folders = {}
	for _, name in { "Amenities", "ZooDecor", "ZooPlots" } do
		local f = Workspace:FindFirstChild(name)
		if f then
			table.insert(folders, f)
		end
	end
	if #folders > 0 then
		local camera = Workspace.CurrentCamera
		local pos = s.TouchPos or UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(pos.X, pos.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = folders
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 400, params)
		local inst: Instance? = hit and hit.Instance
		while inst and inst.Parent do
			if inst:IsA("Model") and (inst:GetAttribute("Amenity") or inst:GetAttribute("ZooDecor")) then
				hover = inst
				break
			end
			-- Enclosures placed on bought land (the starter garden's four stay put).
			local n = if inst:IsA("Model") then tonumber(string.match(inst.Name, "^Plot(%d+)$") or "") else nil
			if n and n > ZooPlots.FixedCount and type(inst:GetAttribute("Pen")) == "string" then
				hover = inst :: Model
				break
			end
			inst = inst.Parent
		end
	end
	s.Hover = hover
	s.Highlight.Adornee = hover
	paint(s, false)
end

-- Doing it ------------------------------------------------------------------------------------------

-- Sends queued path cells (painting sends a few at a time).
local function flushPaths(s: State)
	if #s.Queue == 0 or s.Busy then
		return
	end
	local cells = s.Queue
	s.Queue = {}
	local erase = s.Erase
	local style = if s.Tool then (s.Tool :: Tool).Id else nil
	local turn = s.Turn % 4
	s.Busy = true
	task.spawn(function()
		local ok, err = buildRemote:InvokeServer(if erase then "RemovePaths" else "Paths", cells, style, turn)
		s.Busy = false
		for _, c in cells do
			s.Pending[ZooLand.Key(c[1], c[2])] = nil
		end
		s.Cache = nil
		if not ok and err then
			Popup.Toast(err)
		end
		if state == s and #s.Queue > 0 then
			flushPaths(s)
		end
	end)
end

local function queueCell(s: State, cx: number, cz: number)
	local land = landState(s)
	local k = ZooLand.Key(cx, cz)
	for _, c in s.Queue do
		if c[1] == cx and c[2] == cz then
			return
		end
	end
	if s.Erase then
		if not land.Paths[k] then
			return
		end
	else
		local tool = s.Tool
		local ok, reason = ZooLand.CheckPath(land, cx, cz, if tool then tool.Id else nil, s.Turn % 4)
		if not ok then
			if not s.Painting then
				Popup.Toast(reason or "A path can't go there.")
			end
			return
		end
		s.Pending[k] = true
	end
	table.insert(s.Queue, { cx, cz })
end

-- Lays (or takes up) every cell on the line from the last painted cell to this one, so a quick
-- drag doesn't leave gaps.
local function paintTo(s: State, cx: number, cz: number)
	local last = s.LastCell
	if last and last[1] == cx and last[2] == cz then
		return
	end
	if last then
		local dx, dz = cx - last[1], cz - last[2]
		local steps = math.max(math.abs(dx), math.abs(dz))
		local x, z = last[1], last[2]
		-- Walk along one axis then the other, so the path stays joined edge to edge.
		for _ = 1, math.abs(dx) do
			x += if dx > 0 then 1 else -1
			queueCell(s, x, z)
		end
		for _ = 1, math.abs(dz) do
			z += if dz > 0 then 1 else -1
			queueCell(s, x, z)
		end
		if steps == 0 then
			queueCell(s, cx, cz)
		end
	else
		queueCell(s, cx, cz)
	end
	s.LastCell = { cx, cz }
end

-- A small yes/no box; yields until the player answers. True = go ahead.
local function confirm(text: string, yes: string): boolean
	local answered = Instance.new("BindableEvent")
	local result = false
	local popup = Popup.Open("PathConfirm", 440, 220, { Title = "Build over the path?", TitleColor = Theme.Sun, CloseButton = false })
	local body = Theme.Body(popup.Panel, text, 20, UDim2.new(1, -48, 0, 90), UDim2.fromOffset(24, 30))
	body.TextWrapped = true
	local no = Theme.Button(popup.Panel, "Cancel", Theme.ButtonCream, UDim2.new(0.5, -36, 0, 56), UDim2.new(0, 24, 1, -80))
	local go = Theme.Button(popup.Panel, yes, Theme.Leaf, UDim2.new(0.5, -36, 0, 56), UDim2.new(0.5, 12, 1, -80))
	no.Activated:Connect(function()
		answered:Fire()
	end)
	go.Activated:Connect(function()
		result = true
		answered:Fire()
	end)
	answered.Event:Wait()
	popup:Close()
	answered:Destroy()
	return result
end

local function act(s: State)
	if s.Busy then
		return
	end
	local tool = s.Tool
	if not tool then
		-- Move mode: pick the thing up; it follows the pointer until it's put down.
		local model = s.Hover
		if not model then
			return
		end
		local picked: Tool
		if model:GetAttribute("Amenity") then
			picked = { Kind = "Amenity", Id = model:GetAttribute("K") :: string, Move = { X = model:GetAttribute("X") :: number, Z = model:GetAttribute("Z") :: number } } :: Tool
			s.Turn = (model:GetAttribute("T") :: number?) or 0
		elseif model:GetAttribute("ZooDecor") then
			picked = { Kind = "Decor", Id = model:GetAttribute("P") :: string, Move = { Index = model:GetAttribute("I") :: number } } :: Tool
			s.Turn = (model:GetAttribute("R") :: number?) or 0
		else
			local n = tonumber(string.match(model.Name, "^Plot(%d+)$") or "") :: number
			picked = { Kind = "Enclosure", Id = model:GetAttribute("Pen") :: string, Move = { Plot = n } } :: Tool
			s.Turn = ZooPlots.Turns[n] or 0
		end
		local turn = s.Turn
		setTool(s, picked)
		s.Turn = turn
		return
	end
	local spot = s.Spot
	if not spot then
		return
	end
	if tool.Kind == "Path" then
		paintTo(s, spot.X, spot.Z)
		flushPaths(s)
		return
	end
	if not spot.Ok then
		Popup.Toast(spot.Reason or "That won't fit there.")
		return
	end
	-- Bunting and string lights: the first click only picks where the first post goes.
	local from = s.From
	if spanOf(tool) and not from then
		s.From = Vector3.new(spot.X, GROUND, spot.Z)
		if Theme.IsTouch() then
			s.TouchPos = nil -- the next tap picks the second spot
			s.Spot = nil
		end
		setTitle(s)
		return
	end
	local startAt = if from then { X = from.X, Z = from.Z } else spot
	local x2, z2 = if from then spot.X else nil, if from then spot.Z else nil
	-- Building over paths takes them up (Cam, 17 Dec): check first.
	if tool.Kind == "Enclosure" then
		local under = #ZooLand.PathsUnderEnclosure(landState(s), spot.X, spot.Z)
		if under > 0 then
			s.Busy = true
			local go = confirm(("This will remove %d path tile%s under the enclosure (you get their coins back)."):format(under, if under == 1 then "" else "s"), "Build here")
			s.Busy = false
			if not go or state ~= s then
				return
			end
		end
	end
	s.Busy = true
	local ok, err
	local move = tool.Move
	if move then
		if tool.Kind == "Amenity" then
			ok, err = amenityRemote:InvokeServer("Move", move.X, move.Z, spot.X, spot.Z, s.Turn)
		elseif tool.Kind == "Enclosure" then
			ok, err = buildRemote:InvokeServer("MoveEnclosure", move.Plot, spot.X, spot.Z, s.Turn)
		else
			ok, err = buildRemote:InvokeServer("MoveDecor", move.Index, startAt.X, startAt.Z, s.Turn, x2, z2)
		end
		s.Busy = false
		s.Cache = nil
		if ok then
			setTool(s, nil) -- back to move mode, ready for the next thing
			s.LastTool = nil
		else
			Popup.Toast(err or "Couldn't move that there.")
		end
		return
	end
	if tool.Kind == "Amenity" then
		ok, err = amenityRemote:InvokeServer("Place", tool.Id, spot.X, spot.Z, s.Turn)
	elseif tool.Kind == "Enclosure" then
		ok, err = buildRemote:InvokeServer("Enclosure", tool.Id, spot.X, spot.Z, s.Turn)
	else
		ok, err = buildRemote:InvokeServer("Decor", tool.Id, startAt.X, startAt.Z, s.Turn, x2, z2)
	end
	s.Busy = false
	s.Cache = nil
	if ok and from and state == s then
		s.From = nil -- ready for the next one
		setTitle(s)
	end
	if not ok then
		Popup.Toast(err or "Couldn't place that.")
	elseif tool.Kind == "Enclosure" then
		-- One enclosure at a time: they're a big buy. Next, it needs a path and an animal.
		ZooPlacer.Stop()
		Popup.Toast("Enclosure built! Lay a path beside it, then walk up to its sign to add an animal.")
	end
end

-- Start and stop ------------------------------------------------------------------------------------

function ZooPlacer.Stop()
	local s = state
	if not s then
		return
	end
	state = nil
	for _, c in s.Conns do
		c:Disconnect()
	end
	if s.Ghost then
		s.Ghost:Destroy()
	end
	s.Highlight:Destroy()
	s.Gui:Destroy()
	ProximityPromptService.Enabled = true
end

function ZooPlacer.IsActive(): boolean
	return state ~= nil
end

-- Starts build mode with this item (nil = move mode). onMenu reopens the build menu.
function ZooPlacer.Start(tool: Tool?, onMenu: () -> ())
	ZooPlacer.Stop()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "ZooPlacer"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets

	local top = Instance.new("Frame")
	top.Name = "Info"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 12)
	top.Size = UDim2.fromOffset(520, 74)
	top.BackgroundColor3 = Theme.Panel
	top.Parent = gui
	Theme.Round(top, 30)
	Theme.Stroke(top, 3)
	local title = Theme.Label(top, "", UDim2.new(1, -40, 0, 34), UDim2.fromOffset(20, 6))
	Theme.MaxText(title, 28)
	local hint = Theme.Body(top, "", 15, UDim2.new(1, -40, 0, 22), UDim2.fromOffset(20, 44))

	local bar = Instance.new("Frame")
	bar.Name = "Buttons"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -30)
	bar.Size = UDim2.fromOffset(0, 70)
	bar.AutomaticSize = Enum.AutomaticSize.X
	bar.BackgroundTransparency = 1
	bar.Parent = gui
	local barLayout = Instance.new("UIListLayout")
	barLayout.FillDirection = Enum.FillDirection.Horizontal
	barLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	barLayout.Padding = UDim.new(0, 22)
	barLayout.SortOrder = Enum.SortOrder.LayoutOrder
	barLayout.Parent = bar
	local function round(icon: string, name: string, color: Color3, order: number, size: number?): TextButton
		local b = Theme.IconButton(bar, icon, name, color, size or 62)
		b.LayoutOrder = order
		return b
	end
	local rotate = round("↻", "Turn", Theme.ButtonCream, 1)
	local mode = round("✋", "Pick up", Theme.ButtonCream, 2)
	local place = round("✓", "Place", Theme.Leaf, 3, 80)
	local menu = round("▦", "Menu", Theme.ButtonCream, 4)
	local sell = round("🪙", "Sell", Theme.Sun, 3)
	sell.LayoutOrder = 3
	local done = round("✕", "Done", Theme.Peach, 5)
	caption(rotate, "Turn", "R")
	caption(done, "Done", "Q")

	local camera = Workspace.CurrentCamera
	local fitBar = Instance.new("UIScale")
	fitBar.Parent = bar
	local fitTop = Instance.new("UIScale")
	fitTop.Parent = top
	local function refit()
		local x = camera.ViewportSize.X
		fitBar.Scale = math.min(1, (x - 300) / 460)
		fitTop.Scale = math.min(1, (x - 24) / 520)
	end
	refit()
	gui.Parent = player:WaitForChild("PlayerGui")

	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = Workspace.CurrentCamera

	local s: State = {
		Tool = nil,
		LastTool = nil,
		Erase = tool ~= nil and tool.Erase == true,
		Turn = 0,
		Ghost = nil,
		Highlight = highlight,
		Gui = gui,
		Title = title,
		Hint = hint,
		ModeButton = mode,
		PlaceButton = place,
		SellButton = sell,
		RotateButton = rotate,
		Conns = {},
		Spot = nil,
		From = nil,
		SpanKey = nil,
		Hover = nil,
		TouchPos = nil,
		Busy = false,
		Painting = false,
		LastCell = nil,
		Queue = {},
		Pending = {},
		Cache = nil,
		CacheAt = 0,
	}
	state = s
	ProximityPromptService.Enabled = false
	setTool(s, tool)

	local function toggleMode()
		local current = s.Tool
		if s.From then
			s.From = nil -- pick the first post again
			setTitle(s)
		elseif current and current.Move then
			setTool(s, nil)
		elseif current and current.Kind == "Path" then
			s.Erase = not s.Erase
			setTitle(s)
		elseif current then
			setTool(s, nil)
		elseif s.LastTool then
			setTool(s, s.LastTool)
		else
			ZooPlacer.Stop()
			onMenu()
		end
	end
	local function turn()
		local current = s.Tool
		if current and current.Kind == "Decor" then
			s.Turn = (s.Turn + Config.ZooDecor.TurnStep) % 360
		else
			s.Turn = (s.Turn + 1) % 4
		end
		if current and current.Kind == "Path" then
			setTitle(s) -- the hint says which way the bricks run
		end
	end

	table.insert(s.Conns, rotate.Activated:Connect(turn))
	table.insert(s.Conns, mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, menu.Activated:Connect(function()
		ZooPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, done.Activated:Connect(ZooPlacer.Stop))
	-- Selling the thing being moved: its coins back (enclosures come down from their sign).
	table.insert(s.Conns, sell.Activated:Connect(function()
		local current = s.Tool
		local move = current and current.Move
		if not current or not move or s.Busy then
			return
		end
		s.Busy = true
		local ok, err
		if current.Kind == "Amenity" then
			ok, err = amenityRemote:InvokeServer("Remove", move.X, move.Z)
		else
			ok, err = buildRemote:InvokeServer("RemoveDecor", move.Index)
		end
		s.Busy = false
		s.Cache = nil
		if ok then
			setTool(s, nil)
			s.LastTool = nil
		else
			Popup.Toast(err or "Couldn't sell that.")
		end
	end))
	table.insert(s.Conns, place.Activated:Connect(function()
		if s.Spot then
			act(s)
		else
			Popup.Toast("Tap a spot first.")
		end
	end))
	table.insert(s.Conns, camera:GetPropertyChangedSignal("ViewportSize"):Connect(refit))
	local inputConn = Theme.OnInputChanged(function()
		if state == s then
			setTitle(s)
			caption(rotate, "Turn", "R")
			caption(done, "Done", "Q")
		end
	end)
	if inputConn then
		table.insert(s.Conns, inputConn)
	end

	table.insert(s.Conns, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or state ~= s then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			s.TouchPos = nil
			if s.Tool and (s.Tool :: Tool).Kind == "Path" then
				updateTool(s)
				s.Painting = true
				s.LastCell = nil
			end
			act(s)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			s.TouchPos = Vector2.new(input.Position.X, input.Position.Y + GuiService:GetGuiInset().Y)
			if s.Tool then
				updateTool(s)
				if (s.Tool :: Tool).Kind == "Path" then
					s.LastCell = nil
					act(s) -- paths go down as you tap
				end
			else
				updateRemove(s)
				act(s)
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			turn()
		elseif input.KeyCode == Enum.KeyCode.X then
			toggleMode()
		elseif input.KeyCode == Enum.KeyCode.Q then
			ZooPlacer.Stop()
		end
	end))
	table.insert(s.Conns, UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			s.Painting = false
			s.LastCell = nil
			flushPaths(s)
		end
	end))
	table.insert(s.Conns, UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			s.TouchPos = nil
		end
	end))
	local sinceFlush = 0
	table.insert(s.Conns, RunService.RenderStepped:Connect(function(dt)
		if state ~= s then
			return
		end
		if s.Tool then
			updateTool(s)
			local spot = s.Spot
			if s.Painting and spot then
				paintTo(s, spot.X, spot.Z)
			end
			sinceFlush += dt
			if sinceFlush > 0.15 then
				sinceFlush = 0
				flushPaths(s)
			end
		else
			updateRemove(s)
		end
	end))
end

-- Keeps ZooPlots (shared) in step with the enclosures the player has placed, for build mode,
-- decorating and the Build button.
function ZooPlacer.StartSync()
	local function watch(root: Instance)
		local function sync()
			ZooPlots.Sync(ZooLand.DecodePlots(root:GetAttribute("Placed") :: string?))
		end
		root:GetAttributeChangedSignal("Placed"):Connect(sync)
		sync()
	end
	task.spawn(function()
		watch(Workspace:WaitForChild("ZooPlots"))
	end)
end

return ZooPlacer
