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
-- A see-through ghost follows the mouse, green when it fits, red when it doesn't.
-- Touch (Cam, 21 Dec) has its own view and gestures (BuildCamera): the ghost starts on a free
-- spot in the middle of the screen; drag it, or tap somewhere to send it there, then press
-- Place (or tap the ghost). The next one is ready beside it. Paths: drag a finger to draw a
-- straight line or a corner, which goes down when you let go. Dragging anywhere else slides
-- the view; two fingers slide, pinch and twist it.
-- With no item picked it's move mode: tap an enclosure (on bought land), building or decoration
-- to pick it up, then put it down somewhere else for free, or sell it for its coins back.
-- The server makes the real checks (AmenityService, ZooBuildService); this is only the preview.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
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
local BuildCamera = require(script.Parent:WaitForChild("BuildCamera"))
local BuildControls = require(script.Parent:WaitForChild("BuildControls"))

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
local MAX_STROKE = 40 -- path tiles in one touch drag (the server takes 60 at a time)
local FINGERS = "Two fingers move and zoom"

type Spot = { X: number, Z: number, Ok: boolean, Reason: string? }

-- A path being drawn with a finger: from the first cell to the one under the finger.
type Stroke = { From: { number }, To: { number }, AlongX: boolean?, Cells: { { number } }, Ghosts: Folder }

type State = {
	Tool: Tool?,
	LastTool: Tool?,
	Erase: boolean, -- path tool: taking tiles up
	Turn: number, -- quarter turns (enclosures, buildings) or degrees (decor)
	Ghost: Instance?,
	Highlight: Highlight,
	Controls: BuildControls.Controls,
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
	View: BuildCamera.Session?, -- the touch view, while building with touch
	Aim: Vector3?, -- touch: where on the ground the ghost is
	Grab: Vector3, -- touch: from the finger to the ghost, so it doesn't jump when you grab it
	Stroke: Stroke?,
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

local caption = BuildControls.Caption
local icon = BuildControls.Icon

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
		icon(s.ModeButton, "Plus")
		caption(s.ModeButton, "Place", "X")
		return
	end
	icon(s.ModeButton, "Hand")
	caption(s.ModeButton, "Move", "X")
	if span then
		local info = ZooLand.DecorById[tool.Id :: string]
		s.Title.Text = if tool.Move then ("Moving: %s"):format(info.Name)
			else ("%s %s  ·  %s"):format(info.Icon, info.Name, if info.Price > 0 then Economy.Format(info.Price) .. " coins" else "free")
		local verb = if touch then "Drag it into place, then Place," else "Click"
		if s.From then
			s.Hint.Text = ("%s to put up the second post, %d to %d squares away"):format(verb, Config.ZooDecor.SpanMin, Config.ZooDecor.SpanMax)
			icon(s.ModeButton, "Cross")
			caption(s.ModeButton, "Start again", "X")
		else
			s.Hint.Text = ("%s to put up the first post"):format(verb)
			if tool.Move then
				icon(s.ModeButton, "Cross")
				caption(s.ModeButton, "Cancel", "X")
			end
		end
		return
	end
	if tool.Move then
		icon(s.ModeButton, "Cross")
		caption(s.ModeButton, "Cancel", "X")
		local name = if tool.Kind == "Enclosure" then (PenCatalog.ById[tool.Id :: string] or { Name = "Enclosure" }).Name
			elseif tool.Kind == "Amenity" then Amenities.ById[tool.Id :: string].Name
			else ZooLand.DecorById[tool.Id :: string].Name
		s.Title.Text = ("Moving: %s"):format(name)
		s.Hint.Text = if tool.Kind == "Enclosure" then "Its animals and decor come too. Turn the sign to face your path"
			elseif touch then "Drag it where it should go, then Place. Or sell it back"
			else "Click where it should go. Or sell it for its coins back"
		return
	end
	if tool.Kind == "Path" then
		if s.Erase then
			s.Title.Text = "⛏ Dig up paths"
			s.Hint.Text = if touch then "Tap or drag over paths to dig them up (coins back)" else "Click or drag over path tiles to dig them back to grass (coins back)"
			icon(s.ModeButton, "Plus")
			caption(s.ModeButton, "Lay paths", "X")
		else
			local style = ZooLand.PathStyleById[tool.Id or Config.Land.DefaultPathStyle]
			s.Title.Text = ("%s %s  ·  %s"):format(style.Icon, style.Name, if style.Price > 0 then Economy.Format(style.Price) .. " coins a tile" else "free")
			local dir = if s.Turn % 2 == 0 then "one way" else "the other way"
			s.Hint.Text = if touch then "Drag a finger to draw a path. Two fingers move the view"
				else ("Click, or hold and drag, to lay paths. R turns them (bricks run %s)"):format(dir)
			caption(s.ModeButton, "Take up", "X")
		end
	elseif tool.Kind == "Enclosure" then
		local pen = PenCatalog.ById[tool.Id :: string]
		s.Title.Text = ("%s  ·  %s coins"):format(if pen then pen.Name else "Enclosure", Economy.Format(if pen then pen.Cost else 0))
		s.Hint.Text = if touch then "Drag it into place and turn the sign to face your path" else "Turn it so the sign faces your path. Visitors look in from a path beside it"
	elseif tool.Kind == "Amenity" then
		local kind = Amenities.ById[tool.Id :: string]
		s.Title.Text = ("%s %s  ·  %s coins"):format(kind.Icon, kind.Name, Economy.Format(kind.Price))
		s.Hint.Text = if touch then "Drag it into place. " .. FINGERS else "Click the grass or a path to place it"
	elseif tool.Kind == "Decor" then
		local info = ZooLand.DecorById[tool.Id :: string]
		s.Title.Text = ("%s %s  ·  %s"):format(info.Icon, info.Name, if info.Price > 0 then Economy.Format(info.Price) .. " coins" else "free")
		s.Hint.Text = if touch then "Drag it into place. " .. FINGERS else "Click anywhere on the grass to place it"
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

-- Touch: puts a new ghost on the nearest free spot (defined with the other touch code below).
local aimNewGhost: (s: State) -> ()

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
	aimNewGhost(s)
	setTitle(s)
end

-- Pointer -----------------------------------------------------------------------------------------

local function pointerGround(s: State): Vector3?
	if s.View then
		return s.Aim
	end
	local pos = UserInputService:GetMouseLocation()
	return BuildCamera.Hit(Workspace.CurrentCamera:ViewportPointToRay(pos.X, pos.Y), GROUND)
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

-- Where this tool would go for a point on the ground, whether it fits, and where its ghost sits.
local function evaluate(s: State, tool: Tool, p: Vector3): (Spot, CFrame)
	local land = landState(s)
	if tool.Kind == "Path" then
		local cx, cz = ZooLand.CellOf(p.X, p.Z)
		local ok, reason
		if s.Erase then
			ok = land.Paths[ZooLand.Key(cx, cz)] == true
			reason = if ok then nil else "There's no path of yours there."
		else
			ok, reason = ZooLand.CheckPath(land, cx, cz, tool.Id, s.Turn % 4)
		end
		return { X = cx, Z = cz, Ok = ok, Reason = reason },
			CFrame.new(ZooLand.CellCentre(cx, cz)) * CFrame.Angles(0, math.rad(90 * (s.Turn % 4)), 0)
	elseif tool.Kind == "Enclosure" then
		local cx, cz = ZooLand.PlotCornerNear(p.X, p.Z)
		local ok, reason = ZooLand.CheckEnclosure(land, cx, cz, s.Turn, if tool.Move then tool.Move.Plot else nil)
		return { X = cx, Z = cz, Ok = ok, Reason = reason },
			CFrame.new(ZooLand.PlotCentre({ X = cx, Z = cz, T = s.Turn })) * CFrame.Angles(0, math.rad(90 * s.Turn), 0)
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
		return { X = hx, Z = hz, Ok = ok, Reason = reason }, Amenities.CFrame(kind, hx, hz, s.Turn, GROUND)
	end
	local info = ZooLand.DecorById[tool.Id :: string]
	local x, z = math.floor(p.X * 4 + 0.5) / 4, math.floor(p.Z * 4 + 0.5) / 4
	local ok, reason = ZooLand.CheckDecor(land, info, x, z, if tool.Move then tool.Move.Index else nil)
	return { X = x, Z = z, Ok = ok, Reason = reason }, CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(s.Turn), 0)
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
	local spot, cframe = evaluate(s, tool, p)
	s.Spot = spot
	if ghost:IsA("Model") then
		ghost:PivotTo(cframe)
	end
	ghost.Parent = Workspace.CurrentCamera
	paint(s, spot.Ok)
end

-- What the pointer is on in move mode (touch passes where the tap was).
local function updateRemove(s: State, tap: Vector2?)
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
		local pos = tap or UserInputService:GetMouseLocation()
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

-- Touch: after placing one, the next is ready on a free spot beside it (defined below).
local hopAlong: (s: State, tool: Tool) -> ()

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
		if s.View then
			-- The second post starts a little way off, ready to drag.
			s.Aim = (s.From :: Vector3) + s.View.Right() * CELL * (Config.ZooDecor.SpanMin + 1)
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
	if ok and state == s and s.View and tool.Kind ~= "Enclosure" then
		hopAlong(s, tool)
	end
	if not ok then
		Popup.Toast(err or "Couldn't place that.")
	elseif tool.Kind == "Enclosure" then
		-- One enclosure at a time: they're a big buy. Next, it needs a path and an animal.
		ZooPlacer.Stop()
		Popup.Toast("Enclosure built! Lay a path beside it, then walk up to its sign to add an animal.")
	end
end

-- Touch -------------------------------------------------------------------------------------------

-- The nearest free spot to a point, at least minAway from it, trying the screen's right first.
local function freeSpot(s: State, tool: Tool, from: Vector3, step: number, minAway: number): Vector3?
	local view = s.View
	if not view then
		return nil
	end
	local span = spanOf(tool)
	local right = view.Right()
	local up = Vector3.new(right.Z, 0, -right.X)
	for ring = 0, 8 do
		if ring * step >= minAway then
			for _, d in { right, -right, -up, up, right - up, right + up, -right - up, -right + up } do
				local p = from + d * ring * step
				local ok
				if span then
					local x, z = ZooLand.SnapPost(p.X, p.Z)
					ok = ZooLand.CheckPost(landState(s), x, z, if tool.Move then tool.Move.Index else nil)
				else
					ok = evaluate(s, tool, p).Ok
				end
				if ok then
					return p
				end
				if ring == 0 then
					break
				end
			end
		end
	end
	return nil
end

function aimNewGhost(s: State)
	local view, tool = s.View, s.Tool
	if not view then
		return
	end
	if not tool or tool.Kind == "Path" then
		s.Aim = nil -- nothing to show until a finger's down
	elseif not tool.Move then
		local focus = view.Focus()
		s.Aim = freeSpot(s, tool, focus, CELL, 0) or focus
	end
end

function hopAlong(s: State, tool: Tool)
	local at = s.Aim
	if not at then
		return
	end
	local step = CELL
	if tool.Kind == "Amenity" then
		local kind = Amenities.ById[tool.Id :: string]
		step = math.max(kind.W, kind.D) * CELL
	elseif tool.Kind == "Decor" then
		step = math.max(2, ZooLand.DecorById[tool.Id :: string].Radius * 2 + 0.5)
	end
	s.Aim = freeSpot(s, tool, at, step, step) or at
end

-- The cells from one to another: straight, or round one corner. The first way you drag is the
-- way it sets off, so a wobbly finger still draws a tidy path, and dragging back shortens it.
local function strokeCells(stroke: Stroke): { { number } }
	local x, z = stroke.From[1], stroke.From[2]
	local dx, dz = stroke.To[1] - x, stroke.To[2] - z
	if dx == 0 and dz == 0 then
		stroke.AlongX = nil
	elseif stroke.AlongX == nil then
		stroke.AlongX = math.abs(dx) >= math.abs(dz)
	end
	local cells = { { x, z } }
	local function walk(alongX: boolean)
		local by = if alongX then dx else dz
		for _ = 1, math.abs(by) do
			if #cells >= MAX_STROKE then
				return
			end
			if alongX then
				x += math.sign(by)
			else
				z += math.sign(by)
			end
			table.insert(cells, { x, z })
		end
	end
	walk(stroke.AlongX == true)
	walk(stroke.AlongX ~= true)
	return cells
end

local function drawStroke(s: State, stroke: Stroke)
	local tool = s.Tool :: Tool
	stroke.Ghosts:ClearAllChildren()
	stroke.Cells = {}
	local land = landState(s)
	for _, cell in strokeCells(stroke) do
		local centre = ZooLand.CellCentre(cell[1], cell[2])
		local spot, cframe = evaluate(s, tool, centre)
		if spot.Ok then
			table.insert(stroke.Cells, cell)
		end
		if spot.Ok and not s.Erase and s.Ghost and s.Ghost:IsA("Model") then
			local tile = s.Ghost:Clone() :: Model
			tile:PivotTo(cframe)
			tile.Parent = stroke.Ghosts
		elseif spot.Ok or not land.Paths[ZooLand.Key(cell[1], cell[2])] then
			-- Red: a tile that will be dug up, or somewhere a path can't go.
			ghostPart(stroke.Ghosts, Vector3.new(CELL - 0.2, 0.5, CELL - 0.2), CFrame.new(centre + Vector3.new(0, 0.25, 0)), BAD, if spot.Ok then 0.35 else 0.75)
		end
	end
	local n = #stroke.Cells
	local style = ZooLand.PathStyleById[tool.Id or Config.Land.DefaultPathStyle]
	s.Title.Text = ("%d tile%s"):format(n, if n == 1 then "" else "s")
		.. (if s.Erase then " to dig up" elseif style.Price > 0 then ("  ·  %s coins"):format(Economy.Format(n * style.Price)) else "  ·  free")
end

local function endStroke(s: State, lay: boolean)
	local stroke = s.Stroke
	if not stroke then
		return
	end
	s.Stroke = nil
	stroke.Ghosts:Destroy()
	setTitle(s)
	if not lay then
		return
	end
	if #stroke.Cells == 0 then
		Popup.Toast(if s.Erase then "There's no path of yours there." else "A path can't go there.")
		return
	end
	for _, cell in stroke.Cells do
		queueCell(s, cell[1], cell[2])
	end
	flushPaths(s)
end

local function beginStroke(s: State, pos: Vector2): boolean
	local view = s.View
	local p = view and view.Ground(pos)
	if not p then
		return false
	end
	local cx, cz = ZooLand.CellOf(p.X, p.Z)
	local ghosts = Instance.new("Folder")
	ghosts.Name = "PathStroke"
	ghosts.Parent = Workspace.CurrentCamera
	local stroke: Stroke = { From = { cx, cz }, To = { cx, cz }, Cells = {}, Ghosts = ghosts }
	s.Stroke = stroke
	drawStroke(s, stroke)
	return true
end

-- Picks up the thing under a tap in move mode: its ghost starts right where it stands.
local function pickUpAt(s: State, pos: Vector2)
	updateRemove(s, pos)
	local model = s.Hover
	if not model then
		return
	end
	act(s)
	local tool = s.Tool
	local move = tool and tool.Move
	if not tool or not move then
		return
	end
	if tool.Kind == "Enclosure" then
		s.Aim = ZooPlots.Centres[move.Plot :: number]
	elseif tool.Kind == "Amenity" then
		s.Aim = Amenities.CFrame(Amenities.ById[tool.Id :: string], move.X :: number, move.Z :: number, s.Turn, GROUND).Position
	else
		s.Aim = Vector3.new(model:GetAttribute("X") :: number, GROUND, model:GetAttribute("Z") :: number)
	end
end

local function startView(s: State)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local at = if root then root.Position else Workspace.CurrentCamera.CFrame.Position
	-- The view can go anywhere on the land you own, and a little past it.
	local bounds = { MinX = math.huge, MaxX = -math.huge, MinZ = math.huge, MaxZ = -math.huge }
	local owned = landState(s).Owned
	for _, area in ZooAreas.List do
		if area.Id == "Starter" or owned[area.Id] then
			bounds.MinX = math.min(bounds.MinX, area.Bounds.MinX - 10)
			bounds.MaxX = math.max(bounds.MaxX, area.Bounds.MaxX + 10)
			bounds.MinZ = math.min(bounds.MinZ, area.Bounds.MinZ - 10)
			bounds.MaxZ = math.max(bounds.MaxZ, area.Bounds.MaxZ + 10)
		end
	end
	at = Vector3.new(math.clamp(at.X, bounds.MinX, bounds.MaxX), GROUND, math.clamp(at.Z, bounds.MinZ, bounds.MaxZ))
	local function onGhost(pos: Vector2): boolean
		local ghost = s.Ghost
		return ghost ~= nil and ghost.Parent ~= nil and ghost:IsA("Model") and BuildCamera.Touches(ghost, pos)
	end
	local tool = s.Tool
	s.View = BuildCamera.Begin(at, if tool and tool.Kind == "Enclosure" then 85 else 55, bounds, {
		Pick = function(pos)
			local current = s.Tool
			if not current then
				return nil
			elseif current.Kind == "Path" then
				return "Paint"
			end
			return if onGhost(pos) then "Ghost" else nil
		end,
		Tap = function(pos)
			local current = s.Tool
			if s.Busy and not (current and current.Kind == "Path") then
				return
			end
			if not current then
				pickUpAt(s, pos)
			elseif current.Kind == "Path" then
				if beginStroke(s, pos) then
					endStroke(s, true)
				end
			elseif current.Kind ~= "Enclosure" and onGhost(pos) then
				act(s) -- tapping the ghost is the same as Place
			else
				s.Aim = (s.View :: BuildCamera.Session).Ground(pos) or s.Aim
			end
		end,
		DragStart = function(kind, pos)
			if kind == "Paint" then
				beginStroke(s, pos)
			else
				local p = (s.View :: BuildCamera.Session).Ground(pos)
				s.Grab = if p and s.Aim then s.Aim - p else Vector3.zero
			end
		end,
		DragMove = function(kind, pos)
			local p = (s.View :: BuildCamera.Session).Ground(pos)
			if not p then
				return
			end
			if kind == "Paint" then
				local stroke = s.Stroke
				local cx, cz = ZooLand.CellOf(p.X, p.Z)
				if stroke and (stroke.To[1] ~= cx or stroke.To[2] ~= cz) then
					stroke.To = { cx, cz }
					drawStroke(s, stroke)
				end
			elseif not s.Busy then
				s.Aim = p + s.Grab
			end
		end,
		DragEnd = function(kind)
			if kind == "Paint" then
				endStroke(s, true)
			end
		end,
		DragCancel = function(kind)
			if kind == "Paint" then
				endStroke(s, false)
			end
		end,
	})
	aimNewGhost(s)
end

-- Starts or ends the touch view when the player changes between touch and a mouse.
local function syncView(s: State)
	local touch = Theme.IsTouch()
	if touch and not s.View then
		startView(s)
	elseif not touch and s.View then
		endStroke(s, false)
		local view = s.View
		s.View = nil
		s.Aim = nil
		view.Stop()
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
	if s.Stroke then
		s.Stroke.Ghosts:Destroy()
	end
	if s.View then
		s.View.Stop()
	end
	s.Highlight:Destroy()
	s.Controls.Destroy()
	Popup.Placing = false
	ProximityPromptService.Enabled = true
end

function ZooPlacer.IsActive(): boolean
	return state ~= nil
end

-- Starts build mode with this item (nil = move mode). onMenu reopens the build menu.
function ZooPlacer.Start(tool: Tool?, onMenu: () -> ())
	ZooPlacer.Stop()
	local controls = BuildControls.Create("ZooPlacer", "Items", "Pick up")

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
		Controls = controls,
		Title = controls.Title,
		Hint = controls.Hint,
		ModeButton = controls.Mode,
		PlaceButton = controls.Place,
		SellButton = controls.Sell,
		RotateButton = controls.Rotate,
		Conns = {},
		Spot = nil,
		From = nil,
		SpanKey = nil,
		Hover = nil,
		View = nil,
		Aim = nil,
		Grab = Vector3.zero,
		Stroke = nil,
		Busy = false,
		Painting = false,
		LastCell = nil,
		Queue = {},
		Pending = {},
		Cache = nil,
		CacheAt = 0,
	}
	state = s
	Popup.Placing = true
	ProximityPromptService.Enabled = false
	setTool(s, tool)

	local function toggleMode()
		local current = s.Tool
		if s.From then
			if s.View then
				s.Aim = s.From
			end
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

	table.insert(s.Conns, controls.Rotate.Activated:Connect(turn))
	table.insert(s.Conns, controls.Mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, controls.Menu.Activated:Connect(function()
		ZooPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, controls.Done.Activated:Connect(ZooPlacer.Stop))
	-- Selling the thing being moved: its coins back (enclosures come down from their sign).
	table.insert(s.Conns, controls.Sell.Activated:Connect(function()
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
	table.insert(s.Conns, controls.Place.Activated:Connect(function()
		if s.Spot then
			act(s)
		else
			Popup.Toast("Tap a spot on the ground first.")
		end
	end))
	local inputConn = Theme.OnInputChanged(function()
		if state == s then
			syncView(s)
			setTitle(s)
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
			if s.View then
				return
			end
			if s.Tool and (s.Tool :: Tool).Kind == "Path" then
				updateTool(s)
				s.Painting = true
				s.LastCell = nil
			end
			act(s)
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
		elseif not s.View then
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
