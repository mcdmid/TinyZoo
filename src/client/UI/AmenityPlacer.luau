--!strict
-- Placing amenities (toilets, snack stalls...) on the zoo's grass. Works like DecorPlacer:
-- a see-through ghost follows the mouse (or your finger) and snaps to the 5-stud world grid,
-- green when it fits and red when it doesn't. Mouse: click to buy and place. Phone: tap a
-- spot, then the big Place button. Round buttons along the bottom turn it, switch to pick
-- up mode (tap an amenity to get its coins back), go back to the menu, or finish. The server
-- makes the real check (AmenityService); this is only the preview.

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
local MapLayout = require(Shared:WaitForChild("MapLayout"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Amenities") :: RemoteFunction

local AmenityPlacer = {}

local GOOD = Color3.fromRGB(120, 230, 120)
local BAD = Color3.fromRGB(240, 90, 90)
local GROUND = MapLayout.GroundHeight

type State = {
	Kind: Amenities.Kind?,
	Turn: number,
	Ghost: Model?,
	Highlight: Highlight,
	Gui: ScreenGui,
	Title: TextLabel,
	Hint: TextLabel,
	ModeButton: TextButton,
	PlaceButton: TextButton,
	Conns: { RBXScriptConnection },
	Spot: { X: number, Z: number, Ok: boolean, Reason: string? }?,
	Hover: Model?,
	TouchPos: Vector2?,
	Busy: boolean,
}

local state: State? = nil

local function folder(): Instance?
	return Workspace:FindFirstChild("Amenities")
end

local function placed(): { Amenities.Item }
	local items = {}
	local f = folder()
	for _, model in (if f then f:GetChildren() else {}) do
		local k, x, z, t = model:GetAttribute("K"), model:GetAttribute("X"), model:GetAttribute("Z"), model:GetAttribute("T")
		if type(k) == "string" and type(x) == "number" and type(z) == "number" and type(t) == "number" then
			table.insert(items, { K = k, X = x, Z = z, T = t })
		end
	end
	return items
end

local function pointerRay(s: State): Ray
	local camera = Workspace.CurrentCamera
	local pos = s.TouchPos or UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(pos.X, pos.Y)
end

local function caption(button: TextButton, text: string, key: string)
	local label = button:FindFirstChild("Caption") :: TextLabel?
	if label then
		label.Text = if Theme.ShowKeys() then ("%s (%s)"):format(text, key) else text
	end
end

local function setTitle(s: State)
	local touch = Theme.IsTouch()
	if s.Kind then
		local kind = s.Kind :: Amenities.Kind
		s.Title.Text = ("%s %s  ·  %s coins"):format(kind.Icon, kind.Name, Economy.Format(kind.Price))
		s.Hint.Text = if touch then "Tap a grassy spot, then Place" else "Click a grassy spot to place it"
		s.ModeButton.Text = "✋"
		caption(s.ModeButton, "Pick up", "X")
	else
		s.Title.Text = "Pick up mode"
		s.Hint.Text = ("%s an amenity to get its coins back"):format(Theme.Verb())
		s.ModeButton.Text = "✚"
		caption(s.ModeButton, "Place", "X")
	end
	s.PlaceButton.Visible = touch and s.Kind ~= nil
end

local function setKind(s: State, kind: Amenities.Kind?)
	if s.Ghost then
		(s.Ghost :: Model):Destroy()
		s.Ghost = nil
	end
	s.Kind = kind
	s.Spot = nil
	if kind then
		local ghost = AmenityModels.Build(kind.Id)
		if ghost then
			for _, part in ghost:GetDescendants() do
				if part:IsA("BasePart") then
					part.CanCollide = false
					part.CanQuery = false
					part.CastShadow = false
					if part.Name ~= "Root" then
						part.Transparency = math.max(part.Transparency, 0.35)
					end
				end
			end
			ghost.Name = "AmenityGhost"
			s.Ghost = ghost
		end
	end
	s.Highlight.Adornee = s.Ghost
	setTitle(s)
end

local function owned(): { [string]: boolean }
	return ZooAreas.Owned(Players.LocalPlayer:GetAttribute("Areas") :: string?)
end

local function updatePlace(s: State)
	local kind = s.Kind :: Amenities.Kind
	local ghost = s.Ghost
	if not ghost then
		return
	end
	local ray = pointerRay(s)
	if ray.Direction.Y >= -0.01 then
		ghost.Parent = nil
		s.Spot = nil
		return
	end
	local t = (GROUND - ray.Origin.Y) / ray.Direction.Y
	local p = ray.Origin + ray.Direction * t
	local w, d = Amenities.Footprint(kind, s.Turn)
	local x = math.floor(p.X / 5 - w / 2 + 0.5)
	local z = math.floor(p.Z / 5 - d / 2 + 0.5)
	local ok, reason = Amenities.Check(owned(), placed(), kind, x, z, s.Turn)
	s.Spot = { X = x, Z = z, Ok = ok, Reason = reason }
	ghost:PivotTo(Amenities.CFrame(kind, x, z, s.Turn, GROUND))
	ghost.Parent = Workspace.CurrentCamera
	s.Highlight.FillColor = if ok then GOOD else BAD
	s.Highlight.OutlineColor = if ok then GOOD else BAD
	s.PlaceButton.BackgroundColor3 = if ok then Theme.Leaf else Theme.PanelDeep
end

local function updateRemove(s: State)
	local f = folder()
	local hover: Model? = nil
	if f then
		local ray = pointerRay(s)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { f }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 400, params)
		local inst: Instance? = hit and hit.Instance
		while inst and inst ~= f do
			if inst:IsA("Model") and inst:GetAttribute("Amenity") then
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
	if s.Kind then
		local spot = s.Spot
		if not spot then
			return
		end
		if not spot.Ok then
			Popup.Toast(spot.Reason or "That won't fit there.")
			return
		end
		s.Busy = true
		local ok, err = remote:InvokeServer("Place", (s.Kind :: Amenities.Kind).Id, spot.X, spot.Z, s.Turn)
		s.Busy = false
		if not ok then
			Popup.Toast(err or "Couldn't place that.")
		end
	elseif s.Hover then
		local model = s.Hover :: Model
		s.Busy = true
		local ok, err = remote:InvokeServer("Remove", model:GetAttribute("X"), model:GetAttribute("Z"))
		s.Busy = false
		if not ok then
			Popup.Toast(err or "Couldn't pick that up.")
		end
	end
end

function AmenityPlacer.Stop()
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

function AmenityPlacer.IsActive(): boolean
	return state ~= nil
end

-- Starts placing an amenity (or pick up mode with none). onMenu reopens the build menu.
function AmenityPlacer.Start(kindId: string?, onMenu: () -> ())
	AmenityPlacer.Stop()
	local player = Players.LocalPlayer

	local gui = Instance.new("ScreenGui")
	gui.Name = "AmenityPlacer"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets

	local top = Instance.new("Frame")
	top.Name = "Info"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 12)
	top.Size = UDim2.fromOffset(460, 74)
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
		fitTop.Scale = math.min(1, (x - 24) / 460)
	end
	refit()
	gui.Parent = player:WaitForChild("PlayerGui")

	local highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = Workspace.CurrentCamera

	local s: State = {
		Kind = nil,
		Turn = 0,
		Ghost = nil,
		Highlight = highlight,
		Gui = gui,
		Title = title,
		Hint = hint,
		ModeButton = mode,
		PlaceButton = place,
		Conns = {},
		Spot = nil,
		Hover = nil,
		TouchPos = nil,
		Busy = false,
	}
	state = s
	ProximityPromptService.Enabled = false
	setKind(s, if kindId then Amenities.ById[kindId] else nil)

	local lastKind = kindId
	local function toggleMode()
		if s.Kind then
			lastKind = (s.Kind :: Amenities.Kind).Id
			setKind(s, nil)
		elseif lastKind then
			setKind(s, Amenities.ById[lastKind])
		else
			AmenityPlacer.Stop()
			onMenu()
		end
	end
	local function turn()
		s.Turn = (s.Turn + 1) % 4
	end

	table.insert(s.Conns, rotate.Activated:Connect(turn))
	table.insert(s.Conns, mode.Activated:Connect(toggleMode))
	table.insert(s.Conns, menu.Activated:Connect(function()
		AmenityPlacer.Stop()
		onMenu()
	end))
	table.insert(s.Conns, done.Activated:Connect(AmenityPlacer.Stop))
	table.insert(s.Conns, place.Activated:Connect(function()
		if s.Spot then
			act(s)
		else
			Popup.Toast("Tap a grassy spot first.")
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
			act(s)
		elseif input.UserInputType == Enum.UserInputType.Touch then
			s.TouchPos = Vector2.new(input.Position.X, input.Position.Y + GuiService:GetGuiInset().Y)
			if s.Kind then
				updatePlace(s)
			else
				updateRemove(s)
				act(s)
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			turn()
		elseif input.KeyCode == Enum.KeyCode.X then
			toggleMode()
		elseif input.KeyCode == Enum.KeyCode.Q then
			AmenityPlacer.Stop()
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
		if s.Kind then
			updatePlace(s)
		else
			updateRemove(s)
		end
	end))
end

return AmenityPlacer
