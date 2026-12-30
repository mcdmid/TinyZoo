--!strict
-- Placing decor in an enclosure. A see-through ghost of the piece snaps to the enclosure's 5x5
-- grid: green when it fits, red when it doesn't. With a mouse it follows the pointer; click to
-- buy and place it. With touch it stays in front of you (BuildAhead): walk and turn the camera
-- to aim, then press Place. Round buttons turn it, switch to pick up mode, go back to the
-- pieces, or finish; keyboard players can also use R, X and Q. The server makes the real check
-- (UpgradeService); this is only the preview. The camera and your character move as normal
-- while building (Cam's call). Block pieces (climb blocks, dens, pools) snap to the 5x5 grid;
-- decorative pieces (little decor and props) slide freely. A combined enclosure is two 5x5 grids
-- side by side: whichever half you aim at is the one being decorated.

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
local BuildAhead = require(script.Parent:WaitForChild("BuildAhead"))
local BuildControls = require(script.Parent:WaitForChild("BuildControls"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local DecorPlacer = {}

local GOOD = Color3.fromRGB(120, 230, 120)
local BAD = Color3.fromRGB(240, 90, 90)
local LEAVE_DISTANCE = 70 -- studs from the enclosure: walking this far away ends placing

type State = {
	Plot: number, -- the half being aimed at, in a combined enclosure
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
	Ahead: BuildAhead.Session?, -- while building with touch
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

-- Turns count from the lead half's front, so a piece doesn't swing round when it crosses from one
-- half of a combined enclosure to the other.
local function turnFor(s: State): number
	return (s.Turn + ZooPlots.Turns[ZooPlots.LeadOf(s.Plot)] - ZooPlots.Turns[s.Plot]) % 4
end

-- The decor folders of the whole enclosure.
local function decorFolders(plot: number): { Instance }
	local list = {}
	for _, n in ZooPlots.Halves(plot) do
		local folder = decorFolder(n)
		if folder then
			table.insert(list, folder)
		end
	end
	return list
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
			then ("Walk and look around to aim. Up to %d blocks tall"):format(Config.Decor.MaxHeight)
			else ("Click to place  ·  up to %d blocks tall"):format(Config.Decor.MaxHeight)
		icon(s.ModeButton, "Hand")
		caption(s.ModeButton, "Pick up", "X")
	else
		s.Title.Text = "Pick up mode"
		s.Hint.Text = if touch then "Face a piece or tap it to take it back" else "Click a piece to take it back"
		icon(s.ModeButton, "Plus")
		caption(s.ModeButton, if touch then "Add" else "Place", "X")
	end
	s.PlaceButton.Visible = touch
	icon(s.PlaceButton, if s.Info then "Tick" else "Hand")
	caption(s.PlaceButton, if s.Info then "Place" else "Pick up")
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

-- A point in the world as plot-frame studs, in the half of the enclosure it's over (or nearest).
local function inPlot(s: State, p: Vector3): Vector3
	s.Plot = ZooPlots.HalfNear(s.Plot, p)
	return (frame(s.Plot):PointToObjectSpace(p))
end

-- Where the pointer is aiming inside the plot, in plot-frame studs, or nil.
local function aim(s: State): Vector3?
	local ray = pointerRay()
	-- Aim at the top of a placed piece first (to stack on climb blocks), then the floor.
	local folders = decorFolders(s.Plot)
	if #folders > 0 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = folders
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		if hit and hit.Normal.Y > 0.5 then
			return inPlot(s, hit.Position - Vector3.new(0, 0.1, 0))
		end
	end
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	local groundY = ZooPlots.Centres[s.Plot].Y
	local t = (groundY - ray.Origin.Y) / ray.Direction.Y
	return inPlot(s, ray.Origin + ray.Direction * t)
end

-- Touch: the spot in front of the player, in plot-frame studs. It reaches right across the
-- enclosure, so you can stand outside the fence, and never leaves it.
local function aimAhead(s: State, ahead: BuildAhead.Session): Vector3?
	local _, size = ZooPlots.Whole(s.Plot)
	local p = ahead.At(4, math.max(size.X, size.Z) + 1)
	if not p then
		return nil
	end
	local inside = inPlot(s, p)
	local half = ZooPlots.Size / 2
	return Vector3.new(math.clamp(inside.X, -half, half), 0, math.clamp(inside.Z, -half, half))
end

local function updatePlace(s: State)
	local info = s.Info :: DecorKit.Info
	local ghost = s.Ghost
	if not ghost then
		return
	end
	local p = if s.Ahead then aimAhead(s, s.Ahead) else aim(s)
	local half = ZooPlots.Size / 2
	if not p or math.abs(p.X) > half + 6 or math.abs(p.Z) > half + 6 then
		ghost.Parent = nil
		s.Spot = nil
		s.PlaceButton.BackgroundColor3 = Theme.PanelDeep
		return
	end
	local turn = turnFor(s)
	local w, d = DecorKit.Footprint(info, turn)
	local x, z
	if info.Free then
		-- Decorative pieces follow the pointer (kept to 0.05 of a block, like the server).
		x = math.floor(math.clamp((p.X + half) / 5 - w / 2, 0, 5 - w) * 20 + 0.5) / 20
		z = math.floor(math.clamp((p.Z + half) / 5 - d / 2, 0, 5 - d) * 20 + 0.5) / 20
	else
		x = math.clamp(math.floor((p.X + half) / 5 - w / 2 + 0.5), 0, 5 - w)
		z = math.clamp(math.floor((p.Z + half) / 5 - d / 2 + 0.5), 0, 5 - d)
	end
	local ok, result = DecorKit.Check(placedItems(s.Plot), info, x, z, turn)
	local level = if ok then result :: number else 0
	s.Spot = { X = x, Z = z, Ok = ok, Reason = if ok then nil else result :: string }
	ghost:PivotTo(frame(s.Plot) * DecorKit.LocalCFrame(info, x, z, level, turn))
	ghost.Parent = Workspace.CurrentCamera
	s.Highlight.FillColor = if ok then GOOD else BAD
	s.Highlight.OutlineColor = if ok then GOOD else BAD
	s.PlaceButton.BackgroundColor3 = if ok then Theme.Leaf else Theme.PanelDeep
end

-- Touch, pick up mode: the piece nearest to the spot in front of the player (the top one of a
-- stack).
local function pieceAhead(s: State, ahead: BuildAhead.Session): Model?
	local p = aimAhead(s, ahead)
	local folder = decorFolder(s.Plot)
	local best: Model?, bestAway = nil, 5
	for _, piece in (if p and folder then folder:GetChildren() else {}) do
		local name, x, z, l, t = piece:GetAttribute("P"), piece:GetAttribute("X"), piece:GetAttribute("Z"), piece:GetAttribute("L"), piece:GetAttribute("T")
		local info = if type(name) == "string" then DecorKit.Info(name) else nil
		if piece:IsA("Model") and info and type(x) == "number" and type(z) == "number" and type(l) == "number" and type(t) == "number" then
			local w, d = DecorKit.Footprint(info, t)
			local half = ZooPlots.Size / 2
			local away = Vector3.new((x + w / 2) * 5 - half, 0, (z + d / 2) * 5 - half) - (p :: Vector3)
			local score = away.Magnitude - l * 0.1
			if score < bestAway then
				best, bestAway = piece, score
			end
		end
	end
	return best
end

local function showHover(s: State, hover: Model?)
	s.Hover = hover
	s.Highlight.Adornee = hover
	s.Highlight.FillColor = BAD
	s.Highlight.OutlineColor = BAD
	s.PlaceButton.BackgroundColor3 = if hover then Theme.Sun else Theme.PanelDeep
end

local function updateRemove(s: State, tap: Vector2?)
	local folders = decorFolders(s.Plot)
	local hover: Model? = nil
	if #folders > 0 then
		local ray = pointerRay(tap)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = folders
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		local inst: Instance? = hit and hit.Instance
		while inst and inst ~= Workspace do
			if inst:IsA("Model") and inst:GetAttribute("Decor") then
				hover = inst
				s.Plot = ZooPlots.HalfNear(s.Plot, inst:GetPivot().Position) -- the half it's in
				break
			end
			inst = inst.Parent
		end
	end
	showHover(s, hover)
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
			Sounds.Build("CantPlace")
			Popup.Toast(spot.Reason or "That won't fit there.")
			return
		end
		s.Busy = true
		local ok, err = remote:InvokeServer("Place", s.Plot, (s.Info :: DecorKit.Info).Name, spot.X, spot.Z, turnFor(s))
		s.Busy = false
		Sounds.Build(if ok then "PlaceDecor" else "CantPlace")
		if not ok then
			Popup.Toast(err or "Couldn't place that.")
		end
	elseif s.Hover then
		local piece = s.Hover :: Model
		s.Busy = true
		local ok, err = remote:InvokeServer("Remove", s.Plot, piece:GetAttribute("X"), piece:GetAttribute("Z"), piece:GetAttribute("L"))
		s.Busy = false
		if ok then
			Sounds.Build("PickUp")
		else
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
	if s.Ahead then
		s.Ahead.Stop()
	end
	s.Highlight:Destroy()
	s.Controls.Destroy()
	Popup.Placing = false
	ProximityPromptService.Enabled = true
end

function DecorPlacer.IsActive(): boolean
	return state ~= nil
end

-- Starts or ends touch building when the player changes between touch and a mouse.
local function syncTouch(s: State)
	local touch = Theme.IsTouch()
	if touch and not s.Ahead then
		s.Ahead = BuildAhead.Begin(function(pos)
			if not s.Info and not s.Busy then
				updateRemove(s, pos)
				act(s)
			end
		end)
	elseif not touch and s.Ahead then
		local ahead = s.Ahead
		s.Ahead = nil
		ahead.Stop()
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
		Ahead = nil,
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
		if s.Info then
			Sounds.Build("Turn")
		end
	end

	table.insert(s.Conns, controls.Rotate.Activated:Connect(turn))
	table.insert(s.Conns, controls.Mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, controls.Menu.Activated:Connect(function()
		DecorPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, controls.Done.Activated:Connect(DecorPlacer.Stop))

	table.insert(s.Conns, controls.Place.Activated:Connect(function()
		if s.Info or s.Hover then
			act(s)
		else
			Popup.Toast("Walk up to a piece first.")
		end
	end))
	local inputConn = Theme.OnInputChanged(function()
		if state == s then
			syncTouch(s)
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
			if not s.Ahead then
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
		local middle = ZooPlots.Whole(plot)
		if not root or (root.Position - middle).Magnitude > LEAVE_DISTANCE then
			DecorPlacer.Stop()
			return
		end
		if s.Info then
			updatePlace(s)
		elseif s.Ahead then
			if not s.Busy then
				showHover(s, pieceAhead(s, s.Ahead))
			end
		else
			updateRemove(s)
		end
	end))
end

return DecorPlacer
