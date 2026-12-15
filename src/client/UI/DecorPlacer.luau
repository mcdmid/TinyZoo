--!strict
-- Placing decor in an enclosure, Animal Crossing style. A see-through ghost of the piece
-- follows the mouse (or your finger) and snaps to the enclosure's 5x5 grid: green when it
-- fits, red when it doesn't. Click (or tap the same spot twice) to buy and place it. R turns
-- it. Pick up mode lets you click placed pieces to take them back. Q or Done to finish.
-- The server makes the real check (UpgradeService); this is only the preview.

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
	Gui: ScreenGui,
	Title: TextLabel,
	ModeButton: TextButton,
	Conns: { RBXScriptConnection },
	Spot: { X: number, Z: number, Ok: boolean, Reason: string? }?,
	Hover: Model?,
	TouchPos: Vector2?,
	LastTap: { X: number, Z: number }?,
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

local function pointerRay(s: State): Ray
	local camera = Workspace.CurrentCamera
	local pos = s.TouchPos or UserInputService:GetMouseLocation()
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
	ghost.Name = "DecorGhost"
	ghost.Parent = Workspace.CurrentCamera
	return ghost
end

local function setTitle(s: State)
	if s.Info then
		local info = s.Info :: DecorKit.Info
		s.Title.Text = if info.Price == 0 then info.Short .. "  ·  free" else ("%s  ·  %d coins"):format(info.Short, info.Price)
		s.ModeButton.Text = "Pick up (X)"
	else
		s.Title.Text = "Pick up mode: click a piece to take it back"
		s.ModeButton.Text = "Place (X)"
	end
end

local function setPiece(s: State, info: DecorKit.Info?)
	if s.Ghost then
		(s.Ghost :: Model):Destroy()
		s.Ghost = nil
	end
	s.Info = info
	s.Spot = nil
	s.LastTap = nil
	if info then
		s.Ghost = makeGhost(info)
	end
	s.Highlight.Adornee = s.Ghost
	setTitle(s)
end

-- Where the pointer is aiming inside the plot, in plot-frame studs, or nil.
local function aim(s: State): Vector3?
	local ray = pointerRay(s)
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
	local p = aim(s)
	local half = ZooPlots.Size / 2
	if not p or math.abs(p.X) > half + 6 or math.abs(p.Z) > half + 6 then
		ghost.Parent = nil
		s.Spot = nil
		return
	end
	local w, d = DecorKit.Footprint(info, s.Turn)
	local x = math.clamp(math.floor((p.X + half) / 5 - w / 2 + 0.5), 0, 5 - w)
	local z = math.clamp(math.floor((p.Z + half) / 5 - d / 2 + 0.5), 0, 5 - d)
	local ok, result = DecorKit.Check(placedItems(s.Plot), info, x, z, s.Turn)
	local level = if ok then result :: number else 0
	s.Spot = { X = x, Z = z, Ok = ok, Reason = if ok then nil else result :: string }
	ghost:PivotTo(frame(s.Plot) * DecorKit.LocalCFrame(info, x, z, level, s.Turn))
	ghost.Parent = Workspace.CurrentCamera
	s.Highlight.FillColor = if ok then GOOD else BAD
	s.Highlight.OutlineColor = if ok then GOOD else BAD
end

local function updateRemove(s: State)
	local folder = decorFolder(s.Plot)
	local hover: Model? = nil
	if folder then
		local ray = pointerRay(s)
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
	s.Highlight:Destroy()
	s.Gui:Destroy()
	ProximityPromptService.Enabled = true
end

function DecorPlacer.IsActive(): boolean
	return state ~= nil
end

-- Starts placing a piece (or pick up mode with no piece). onMenu reopens the upgrades menu.
function DecorPlacer.Start(plot: number, pen: PenCatalog.Pen, pieceName: string?, onMenu: () -> ())
	DecorPlacer.Stop()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "DecorPlacer"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -16)
	bar.Size = UDim2.fromOffset(760, 128)
	bar.BackgroundColor3 = Theme.Panel
	bar.Parent = gui
	Theme.Round(bar, 18)
	Theme.Stroke(bar, 4)
	local title = Theme.Label(bar, "", UDim2.new(1, -30, 0, 32), UDim2.fromOffset(15, 10))
	local hint = Theme.Label(bar, ("Click to place  ·  R to turn  ·  up to %d blocks tall"):format(Config.Decor.MaxHeight), UDim2.new(1, -30, 0, 20), UDim2.fromOffset(15, 42))
	hint.TextTransparency = 0.3
	local function button(text: string, color: Color3, i: number): TextButton
		return Theme.Button(bar, text, color, UDim2.fromOffset(170, 48), UDim2.fromOffset(15 + (i - 1) * 185, 70))
	end
	local rotate = button("Turn (R)", Theme.ButtonCream, 1)
	local mode = button("Pick up (X)", Theme.ButtonCream, 2)
	local pieces = button("Pieces", Theme.ButtonCream, 3)
	local done = button("Done (Q)", Theme.ButtonGreen, 4)
	gui.Parent = player:WaitForChild("PlayerGui")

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
		Gui = gui,
		Title = title,
		ModeButton = mode,
		Conns = {},
		Spot = nil,
		Hover = nil,
		TouchPos = nil,
		LastTap = nil,
		Busy = false,
		OnMenu = onMenu,
	}
	state = s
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

	table.insert(s.Conns, rotate.Activated:Connect(turn))
	table.insert(s.Conns, mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, pieces.Activated:Connect(function()
		DecorPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, done.Activated:Connect(DecorPlacer.Stop))

	table.insert(s.Conns, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or state ~= s then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			s.TouchPos = nil
			act(s)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			-- Phones: the first tap moves the ghost, a second tap on the same spot places it.
			s.TouchPos = Vector2.new(input.Position.X, input.Position.Y + game:GetService("GuiService"):GetGuiInset().Y)
			if s.Info then
				updatePlace(s)
				local spot = s.Spot
				local last = s.LastTap
				if spot and last and last.X == spot.X and last.Z == spot.Z then
					act(s)
					s.LastTap = nil
				elseif spot then
					s.LastTap = { X = spot.X, Z = spot.Z }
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
			DecorPlacer.Stop()
		end
	end))
	table.insert(s.Conns, UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			s.TouchPos = nil
		end
	end))

	table.insert(s.Conns, RunService.RenderStepped:Connect(function()
		if state ~= s then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or (root.Position - ZooPlots.Centres[plot]).Magnitude > LEAVE_DISTANCE then
			DecorPlacer.Stop()
			return
		end
		if s.Info then
			updatePlace(s)
		else
			updateRemove(s)
		end
	end))
end

return DecorPlacer
