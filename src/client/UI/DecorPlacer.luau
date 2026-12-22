--!strict
-- Placing decor in an enclosure. A see-through ghost of the piece follows the mouse (or
-- your finger) and snaps to the enclosure's 5x5 grid: green when it fits, red when it
-- doesn't. With a mouse, click to buy and place it. With touch the view lifts over the
-- enclosure (BuildCamera): drag the ghost or tap where it should go, then press Place or tap
-- the ghost. Round buttons turn it, switch to pick up mode, go back to the pieces, or finish; keyboard
-- players can also use R, X and Q. The server makes the real check (UpgradeService);
-- this is only the preview. With a mouse, the camera and your character move as normal
-- while building (Cam's call). Block pieces (climb blocks, dens, pools) snap to the 5x5 grid; decorative
-- pieces (little decor and props) slide freely to wherever you point.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local BuildCamera = require(script.Parent:WaitForChild("BuildCamera"))
local BuildControls = require(script.Parent:WaitForChild("BuildControls"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local DecorPlacer = {}

local GOOD = Color3.fromRGB(120, 230, 120)
local BAD = Color3.fromRGB(240, 90, 90)
local LEAVE_DISTANCE = 70 -- studs from the enclosure: walking this far away ends placing

type State = {
	Plot: number,
	Pen: PenCatalog.Pen,
	Info: DecorKit.Info?,
	Turn: number,
	Ghost: Model?,
	Highlight: Highlight,
	Controls: BuildControls.Controls,
	Title: TextLabel,
	Hint: TextLabel,
	ModeButton: TextButton,
	PlaceButton: TextButton,
	Conns: { RBXScriptConnection },
	Spot: { X: number, Z: number, Ok: boolean, Reason: string? }?,
	Hover: Model?,
	View: BuildCamera.Session?, -- the touch view, while building with touch
	Aim: Vector3?, -- touch: where the ghost is, in the enclosure's own space
	Grab: Vector3, -- touch: from the finger to the ghost, so it doesn't jump when you grab it
	Busy: boolean,
	OnMenu: () -> (),
}

local state: State? = nil

local function decorFolder(plot: number): Instance?
	local plots = Workspace:FindFirstChild("ZooPlots")
	local model = plots and plots:FindFirstChild("Plot" .. plot)
	return model and model:FindFirstChild("Decor")
end

local function placedItems(plot: number): { DecorKit.Item }
	local items = {}
	local folder = decorFolder(plot)
	for _, piece in (if folder then folder:GetChildren() else {}) do
		local p, x, z, l, t = piece:GetAttribute("P"), piece:GetAttribute("X"), piece:GetAttribute("Z"), piece:GetAttribute("L"), piece:GetAttribute("T")
		if type(p) == "string" and type(x) == "number" and type(z) == "number" and type(l) == "number" and type(t) == "number" then
			table.insert(items, { P = p, X = x, Z = z, L = l, T = t })
		end
	end
	return items
end

local function frame(plot: number): CFrame
	return CFrame.new(ZooPlots.Centres[plot]) * CFrame.Angles(0, math.rad(90 * ZooPlots.Turns[plot]), 0)
end

local function pointerRay(at: Vector2?): Ray
	local camera = Workspace.CurrentCamera
	local pos = at or UserInputService:GetMouseLocation()
	-- GetMouseLocation includes the top bar inset; ViewportPointToRay wants the same.
	return camera:ViewportPointToRay(pos.X, pos.Y)
end

local function makeGhost(info: DecorKit.Info): Model?
	local source = DecorKit.Model(info.Name)
	if not source then
		return nil
	end
	local ghost = source:Clone()
	local cell = ghost:FindFirstChild("Cell") :: BasePart
	ghost.PrimaryPart = cell
	for _, part in ghost:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if part ~= cell then
				part.Transparency = math.max(part.Transparency, 0.35)
			end
		end
	end
	-- A pool sinks below the floor, so outline the square of floor it will replace (Cam, 18 Dec).
	if info.Floor then
		local function bar(size: Vector3, offset: Vector3, transparency: number)
			local p = Instance.new("Part")
			p.Name = "Outline"
			p.Size = size
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = Color3.new(1, 1, 1)
			p.Transparency = transparency
			p.CFrame = cell.CFrame * CFrame.new(offset)
			p.Parent = ghost
		end
		local edge = 5 - 0.1
		bar(Vector3.new(edge, 0.1, edge), Vector3.new(0, 0.15, 0), 0.7)
		for _, side in { -1, 1 } do
			bar(Vector3.new(edge, 0.3, 0.3), Vector3.new(0, 0.25, side * (edge / 2 - 0.15)), 0.1)
			bar(Vector3.new(0.3, 0.3, edge), Vector3.new(side * (edge / 2 - 0.15), 0.25, 0), 0.1)
		end
	end
	ghost.Name = "DecorGhost"
	ghost.Parent = Workspace.CurrentCamera
	return ghost
end

local caption = BuildControls.Caption
local icon = BuildControls.Icon

local function setTitle(s: State)
	local touch = Theme.IsTouch()
	if s.Info then
		local info = s.Info :: DecorKit.Info
		s.Title.Text = if info.Price == 0 then info.Short .. "  ·  free" else ("%s  ·  %d coins"):format(info.Short, info.Price)
		s.Hint.Text = if touch
			then ("Drag it into place, then Place. Up to %d blocks tall"):format(Config.Decor.MaxHeight)
			else ("Click to place  ·  up to %d blocks tall"):format(Config.Decor.MaxHeight)
		icon(s.ModeButton, "Hand")
		caption(s.ModeButton, "Pick up", "X")
	else
		s.Title.Text = "Pick up mode"
		s.Hint.Text = ("%s a piece to take it back"):format(Theme.Verb())
		icon(s.ModeButton, "Plus")
		caption(s.ModeButton, "Place", "X")
	end
	s.PlaceButton.Visible = touch and s.Info ~= nil
end

local function setPiece(s: State, info: DecorKit.Info?)
	if s.Ghost then
		(s.Ghost :: Model):Destroy()
		s.Ghost = nil
	end
	s.Info = info
	s.Spot = nil
	if info then
		s.Ghost = makeGhost(info)
	end
	s.Highlight.Adornee = s.Ghost
	setTitle(s)
end

-- Where the pointer (or this point on the screen) is aiming inside the plot, in plot-frame
-- studs, or nil.
local function aim(s: State, at: Vector2?): Vector3?
	local ray = pointerRay(at)
	local f = frame(s.Plot)
	-- Aim at the top of a placed piece first (to stack on climb blocks), then the floor.
	local folder = decorFolder(s.Plot)
	if folder then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { folder }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		if hit and hit.Normal.Y > 0.5 then
			return (f:PointToObjectSpace(hit.Position - Vector3.new(0, 0.1, 0)))
		end
	end
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	local groundY = ZooPlots.Centres[s.Plot].Y
	local t = (groundY - ray.Origin.Y) / ray.Direction.Y
	return (f:PointToObjectSpace(ray.Origin + ray.Direction * t))
end

local function updatePlace(s: State)
	local info = s.Info :: DecorKit.Info
	local ghost = s.Ghost
	if not ghost then
		return
	end
	local p = if s.View then s.Aim else aim(s)
	local half = ZooPlots.Size / 2
	if not p or math.abs(p.X) > half + 6 or math.abs(p.Z) > half + 6 then
		ghost.Parent = nil
		s.Spot = nil
		s.PlaceButton.BackgroundColor3 = Theme.PanelDeep
		return
	end
	local w, d = DecorKit.Footprint(info, s.Turn)
	local x, z
	if info.Free then
		-- Decorative pieces follow the pointer (kept to 0.05 of a block, like the server).
		x = math.floor(math.clamp((p.X + half) / 5 - w / 2, 0, 5 - w) * 20 + 0.5) / 20
		z = math.floor(math.clamp((p.Z + half) / 5 - d / 2, 0, 5 - d) * 20 + 0.5) / 20
	else
		x = math.clamp(math.floor((p.X + half) / 5 - w / 2 + 0.5), 0, 5 - w)
		z = math.clamp(math.floor((p.Z + half) / 5 - d / 2 + 0.5), 0, 5 - d)
	end
	local ok, result = DecorKit.Check(placedItems(s.Plot), info, x, z, s.Turn)
	local level = if ok then result :: number else 0
	s.Spot = { X = x, Z = z, Ok = ok, Reason = if ok then nil else result :: string }
	ghost:PivotTo(frame(s.Plot) * DecorKit.LocalCFrame(info, x, z, level, s.Turn))
	ghost.Parent = Workspace.CurrentCamera
	s.Highlight.FillColor = if ok then GOOD else BAD
	s.Highlight.OutlineColor = if ok then GOOD else BAD
	s.PlaceButton.BackgroundColor3 = if ok then Theme.Leaf else Theme.PanelDeep
end

local function updateRemove(s: State, tap: Vector2?)
	local folder = decorFolder(s.Plot)
	local hover: Model? = nil
	if folder then
		local ray = pointerRay(tap)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { folder }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		local inst: Instance? = hit and hit.Instance
		while inst and inst ~= folder do
			if inst:IsA("Model") and inst:GetAttribute("Decor") then
				hover = inst
				break
			end
			inst = inst.Parent
		end
	end
	s.Hover = hover
	s.Highlight.Adornee = hover
	s.Highlight.FillColor = BAD
	s.Highlight.OutlineColor = BAD
end

-- Touch: once a piece is down, the next one waits on the nearest free squares beside it.
local function hopAlong(s: State, x: number, z: number)
	local info = s.Info
	if not info then
		return
	end
	local w, d = DecorKit.Footprint(info, s.Turn)
	local items = placedItems(s.Plot)
	local best: Vector3?, bestAway = nil, math.huge
	for i = -5, 5 do
		for j = -5, 5 do
			local nx, nz = x + i * w, z + j * d
			local away = math.abs(i * w) + math.abs(j * d)
			if away > 0 and away < bestAway and nx >= 0 and nz >= 0 and nx + w <= 5 and nz + d <= 5 and DecorKit.Check(items, info, nx, nz, s.Turn) then
				best, bestAway = Vector3.new((nx + w / 2) * 5 - ZooPlots.Size / 2, 0, (nz + d / 2) * 5 - ZooPlots.Size / 2), away
			end
		end
	end
	s.Aim = best or s.Aim
end

local function act(s: State)
	if s.Busy then
		return
	end
	if s.Info then
		local spot = s.Spot
		if not spot then
			return
		end
		if not spot.Ok then
			Popup.Toast(spot.Reason or "That won't fit there.")
			return
		end
		s.Busy = true
		local ok, err = remote:InvokeServer("Place", s.Plot, (s.Info :: DecorKit.Info).Name, spot.X, spot.Z, s.Turn)
		s.Busy = false
		if not ok then
			Popup.Toast(err or "Couldn't place that.")
		elseif s.View and s.Aim then
			hopAlong(s, spot.X, spot.Z)
		end
	elseif s.Hover then
		local piece = s.Hover :: Model
		s.Busy = true
		local ok, err = remote:InvokeServer("Remove", s.Plot, piece:GetAttribute("X"), piece:GetAttribute("Z"), piece:GetAttribute("L"))
		s.Busy = false
		if not ok then
			Popup.Toast(err or "Couldn't pick that up.")
		end
	end
end

function DecorPlacer.Stop()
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
	if s.View then
		s.View.Stop()
	end
	s.Highlight:Destroy()
	s.Controls.Destroy()
	Popup.Placing = false
	ProximityPromptService.Enabled = true
end

function DecorPlacer.IsActive(): boolean
	return state ~= nil
end

local function startView(s: State)
	local f = frame(s.Plot)
	local centre = ZooPlots.Centres[s.Plot]
	local around = ZooPlots.Size / 2 + 5
	local half = ZooPlots.Size / 2
	-- Keeps the ghost over the enclosure however far the finger goes.
	local function inside(p: Vector3): Vector3
		return Vector3.new(math.clamp(p.X, -half, half), 0, math.clamp(p.Z, -half, half))
	end
	local function onGhost(pos: Vector2): boolean
		return s.Ghost ~= nil and s.Ghost.Parent ~= nil and BuildCamera.Touches(s.Ghost, pos)
	end
	s.Aim = Vector3.zero
	s.View = BuildCamera.Begin(centre, 42, {
		MinX = centre.X - around, MaxX = centre.X + around, MinZ = centre.Z - around, MaxZ = centre.Z + around,
	}, {
		Pick = function(pos)
			return if s.Info and onGhost(pos) then "Ghost" else nil
		end,
		Tap = function(pos)
			if s.Busy then
				return
			end
			if not s.Info then
				updateRemove(s, pos)
				act(s)
				s.Hover = nil
				s.Highlight.Adornee = nil
			elseif onGhost(pos) then
				act(s) -- tapping the ghost is the same as Place
			else
				local p = aim(s, pos)
				if p then
					s.Aim = inside(p)
				end
			end
		end,
		DragStart = function(_, pos)
			-- On the floor's level, so sliding over other pieces doesn't make it jump.
			local p = (s.View :: BuildCamera.Session).Ground(pos)
			s.Grab = if p and s.Aim then s.Aim - f:PointToObjectSpace(p) else Vector3.zero
		end,
		DragMove = function(_, pos)
			local p = (s.View :: BuildCamera.Session).Ground(pos)
			if p and not s.Busy then
				s.Aim = inside(f:PointToObjectSpace(p) + s.Grab)
			end
		end,
		DragEnd = function() end,
		DragCancel = function() end,
	})
end

-- Starts or ends the touch view when the player changes between touch and a mouse.
local function syncView(s: State)
	local touch = Theme.IsTouch()
	if touch and not s.View then
		startView(s)
	elseif not touch and s.View then
		local view = s.View
		s.View = nil
		view.Stop()
	end
end

-- Starts placing a piece (or pick up mode with no piece). onMenu reopens the upgrades menu.
function DecorPlacer.Start(plot: number, pen: PenCatalog.Pen, pieceName: string?, onMenu: () -> ())
	DecorPlacer.Stop()
	local player = Players.LocalPlayer

	local controls = BuildControls.Create("DecorPlacer", "Pieces", "Pick up")

	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = Workspace.CurrentCamera

	local s: State = {
		Plot = plot,
		Pen = pen,
		Info = nil,
		Turn = 0,
		Ghost = nil,
		Highlight = highlight,
		Controls = controls,
		Title = controls.Title,
		Hint = controls.Hint,
		ModeButton = controls.Mode,
		PlaceButton = controls.Place,
		Conns = {},
		Spot = nil,
		Hover = nil,
		View = nil,
		Aim = nil,
		Grab = Vector3.zero,
		Busy = false,
		OnMenu = onMenu,
	}
	state = s
	Popup.Placing = true
	ProximityPromptService.Enabled = false
	setPiece(s, if pieceName then DecorKit.Info(pieceName) else nil)

	local lastPiece = pieceName
	local function toggleMode()
		if s.Info then
			lastPiece = (s.Info :: DecorKit.Info).Name
			setPiece(s, nil)
		elseif lastPiece then
			setPiece(s, DecorKit.Info(lastPiece))
		else
			DecorPlacer.Stop()
			onMenu()
		end
	end
	local function turn()
		s.Turn = (s.Turn + 1) % 4
	end

	table.insert(s.Conns, controls.Rotate.Activated:Connect(turn))
	table.insert(s.Conns, controls.Mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, controls.Menu.Activated:Connect(function()
		DecorPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, controls.Done.Activated:Connect(DecorPlacer.Stop))

	table.insert(s.Conns, controls.Place.Activated:Connect(function()
		if s.Spot then
			act(s)
		else
			Popup.Toast("Tap a spot in the enclosure first.")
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
			if not s.View then
				act(s)
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			turn()
		elseif input.KeyCode == Enum.KeyCode.X then
			toggleMode()
		elseif input.KeyCode == Enum.KeyCode.Q then
			DecorPlacer.Stop()
		end
	end))
	table.insert(s.Conns, RunService.RenderStepped:Connect(function()
		if state ~= s then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not s.View and (not root or (root.Position - ZooPlots.Centres[plot]).Magnitude > LEAVE_DISTANCE) then
			DecorPlacer.Stop()
			return
		end
		if s.Info then
			updatePlace(s)
		elseif not s.View then
			updateRemove(s)
		end
	end))
end

return DecorPlacer
