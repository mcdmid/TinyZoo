--!strict
-- Build mode on the zoo's land (Cam, 16 Dec round 4): one placer for everything that goes on
-- the grass, each with its own snapping (src/shared/ZooLand.luau has the rules):
--   * Paths: 5-stud tiles. Click (or tap) to lay one; hold the mouse and drag to lay a line.
--     The ✋ button switches to taking tiles up.
--   * Enclosures: 5 x 5 tiles on the same grid. Turn chooses which side the sign faces.
--   * Buildings (toilets, stalls...): on a grid half that size, and fine on top of paths.
--   * Decor (trees, benches, lamps...): anywhere on the grass, turned in 45 degree steps.
-- A see-through ghost follows the mouse (or your finger), green when it fits, red when it
-- doesn't. Phones: tap a spot, then the big Place button (paths go down as you tap).
-- With no item picked it's pick up mode: tap a building or decoration to get its coins back.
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
	RotateButton: TextButton,
	Conns: { RBXScriptConnection },
	Spot: Spot?,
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
	local paths = ZooLand.DecodePaths(if root then root:GetAttribute("Paths") :: string? else nil)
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
			decor[i] = { P = p, X = x, Z = z, R = r }
		end
	end
	return {
		Owned = ZooAreas.Owned(Players.LocalPlayer:GetAttribute("Areas") :: string?),
		Paths = paths,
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
	ghostPart(model, Vector3.new(0.6, 4, 0.6), CFrame.new(half + 1.75, 2, 7.5), Color3.fromRGB(192, 133, 73), 0.2)
	ghostPart(model, Vector3.new(0.4, 2.4, 3.6), CFrame.new(half + 1.75, 4.2, 7.5), Color3.fromRGB(192, 133, 73), 0.2)
	model.WorldPivot = CFrame.new()
	return model
end

local function decorGhost(info: ZooLand.DecorInfo): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local model = Instance.new("Model")
	local names = { info.Id }
	for _, extra in info.Extra or {} do
		table.insert(names, extra)
	end
	for _, name in names do
		local source = assets and assets:FindFirstChild(name, true)
		if source and source:IsA("BasePart") then
			local part = source:Clone()
			part.CFrame = CFrame.new(0, part.Size.Y / 2, 0)
			part.Parent = model
		end
	end
	if not model:FindFirstChildWhichIsA("BasePart") then
		-- Assets not loaded: a simple marker instead.
		ghostPart(model, Vector3.new(info.Radius, 3, info.Radius), CFrame.new(0, 1.5, 0), GOOD, 0.4)
	end
	model.WorldPivot = CFrame.new()
	seeThrough(model)
	return model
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
	s.RotateButton.Visible = tool ~= nil and tool.Kind ~= "Path"
	s.PlaceButton.Visible = touch and tool ~= nil and tool.Kind ~= "Path"
	if not tool then
		s.Title.Text = "Pick up mode"
		s.Hint.Text = ("%s a building or decoration to get its coins back"):format(Theme.Verb())
		s.ModeButton.Text = "✚"
		caption(s.ModeButton, "Place", "X")
		return
	end
	s.ModeButton.Text = "✋"
	caption(s.ModeButton, "Pick up", "X")
	if tool.Kind == "Path" then
		if s.Erase then
			s.Title.Text = "Take up paths"
			s.Hint.Text = if touch then "Tap a path tile to take it up (coins back)" else "Click or drag over path tiles to take them up"
			s.ModeButton.Text = "✚"
			caption(s.ModeButton, "Lay paths", "X")
		else
			s.Title.Text = ("🧱 Path  ·  %s coins a tile"):format(Economy.Format(Config.Land.PathPrice))
			s.Hint.Text = if touch then "Tap the grass to lay a tile. Visitors need a path beside each enclosure"
				else "Click, or hold and drag, to lay paths. Visitors need a path beside each enclosure"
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

local function setTool(s: State, tool: Tool?)
	if s.Ghost then
		(s.Ghost :: Instance):Destroy()
		s.Ghost = nil
	end
	if s.Tool then
		s.LastTool = s.Tool
	end
	s.Tool = tool
	s.Spot = nil
	s.Erase = false
	if tool then
		s.Ghost = makeGhost(tool)
		if tool.Kind == "Decor" then
			s.Turn = 0
		elseif tool.Kind == "Enclosure" then
			s.Turn = 0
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

local function updateTool(s: State)
	local tool = s.Tool :: Tool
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
			ok, reason = ZooLand.CheckPath(land, cx, cz)
		end
		spot = { X = cx, Z = cz, Ok = ok, Reason = reason }
		cframe = CFrame.new(ZooLand.CellCentre(cx, cz))
	elseif tool.Kind == "Enclosure" then
		local cx, cz = ZooLand.PlotCornerNear(p.X, p.Z)
		local ok, reason = ZooLand.CheckEnclosure(land, cx, cz, s.Turn)
		spot = { X = cx, Z = cz, Ok = ok, Reason = reason }
		cframe = CFrame.new(ZooLand.PlotCentre({ X = cx, Z = cz, T = s.Turn })) * CFrame.Angles(0, math.rad(90 * s.Turn), 0)
	elseif tool.Kind == "Amenity" then
		local kind = Amenities.ById[tool.Id :: string]
		local hx, hz = Amenities.CornerNear(kind, s.Turn, p.X, p.Z)
		local ok, reason = ZooLand.CheckAmenity(land, kind, hx, hz, s.Turn)
		spot = { X = hx, Z = hz, Ok = ok, Reason = reason }
		cframe = Amenities.CFrame(kind, hx, hz, s.Turn, GROUND)
	else
		local info = ZooLand.DecorById[tool.Id :: string]
		local x, z = math.floor(p.X * 4 + 0.5) / 4, math.floor(p.Z * 4 + 0.5) / 4
		local ok, reason = ZooLand.CheckDecor(land, info, x, z)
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
	for _, name in { "Amenities", "ZooDecor" } do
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
	s.Busy = true
	task.spawn(function()
		local ok, err = buildRemote:InvokeServer(if erase then "RemovePaths" else "Paths", cells)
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
		local ok, reason = ZooLand.CheckPath(land, cx, cz)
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

local function act(s: State)
	if s.Busy then
		return
	end
	local tool = s.Tool
	if not tool then
		local model = s.Hover
		if not model then
			return
		end
		s.Busy = true
		local ok, err
		if model:GetAttribute("Amenity") then
			ok, err = amenityRemote:InvokeServer("Remove", model:GetAttribute("X"), model:GetAttribute("Z"))
		else
			ok, err = buildRemote:InvokeServer("RemoveDecor", model:GetAttribute("I"))
		end
		s.Busy = false
		s.Cache = nil
		if not ok then
			Popup.Toast(err or "Couldn't pick that up.")
		end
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
	s.Busy = true
	local ok, err
	if tool.Kind == "Amenity" then
		ok, err = amenityRemote:InvokeServer("Place", tool.Id, spot.X, spot.Z, s.Turn)
	elseif tool.Kind == "Enclosure" then
		ok, err = buildRemote:InvokeServer("Enclosure", tool.Id, spot.X, spot.Z, s.Turn)
	else
		ok, err = buildRemote:InvokeServer("Decor", tool.Id, spot.X, spot.Z, s.Turn)
	end
	s.Busy = false
	s.Cache = nil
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

-- Starts build mode with this item (nil = pick up mode). onMenu reopens the build menu.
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
		Erase = false,
		Turn = 0,
		Ghost = nil,
		Highlight = highlight,
		Gui = gui,
		Title = title,
		Hint = hint,
		ModeButton = mode,
		PlaceButton = place,
		RotateButton = rotate,
		Conns = {},
		Spot = nil,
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
		if current and current.Kind == "Path" then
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
	end

	table.insert(s.Conns, rotate.Activated:Connect(turn))
	table.insert(s.Conns, mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, menu.Activated:Connect(function()
		ZooPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, done.Activated:Connect(ZooPlacer.Stop))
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
