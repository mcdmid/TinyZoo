--!strict
-- The enclosure plots: 4 fixed ones in the starter area, plus the enclosures the player
-- places on their bought land (free-build land, src/shared/ZooLand.luau; numbered from 5).
-- Each plot has a little wooden sign on its path-side fence, and its prompts are on that sign.
-- Empty plots show a sign and a prompt to build; the player
-- picks one of PenCatalog.Choices(), pays for it, and it pops in. A built plot with room
-- offers the animal gacha (GachaService, which also has gacha luck). Decor pieces are placed
-- from the Build menu (UpgradeService).
--
-- For now the server's zoo belongs to one player (the first to join): the plots are built
-- from their save, and only they can build or spin. Others can walk round and watch.
-- A TOUR server (VisitService) shows a zoo whose keeper is offline: it's built from a
-- read-only copy of their save, nobody owns it, and nothing in it is ever saved.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local Economy = require(Shared:WaitForChild("Economy"))
local DenDoors = require(Shared:WaitForChild("DenDoors"))
local WoodSign = require(script.Parent:WaitForChild("WoodSign"))
local AssetLibrary = require(script.Parent:WaitForChild("AssetLibrary"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local AnimalService = require(script.Parent:WaitForChild("AnimalService"))
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))

local PlotService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local plotPrompt = remotes:WaitForChild("PlotPrompt") :: RemoteEvent
local buildPen = remotes:WaitForChild("BuildPen") :: RemoteFunction
local notice = remotes:WaitForChild("Notice") :: RemoteEvent

local POP_SPREAD = 0.7 -- seconds for the pop to ripple from the middle of the plot to its corners

-- Pen kit pieces animals can walk over: floors, water and small decor (flowers, shells...).
local WALK_OVER = { Floor = true, Water = true, Decor = true, Pool = true }
if StoreVideo.On() then
	WALK_OVER.Decor = nil :: any -- filming (Studio only): animals walk round bowls and flowers, not through them
end

local root: Folder
local owner: Player? = nil
local tourHost: number? = nil -- tour server: the offline keeper's UserId
local tourData: PlayerData.Data? = nil -- and a read-only copy of their save, once loaded
local tourName: string? = nil
local plotModels: { [number]: Model } = {}
local prompts: { [number]: ProximityPrompt } = {}
local baseBoxes: { [number]: { AnimalService.Box } } = {} -- solid parts of the enclosure itself
local decorBoxes: { [number]: { AnimalService.Box } } = {} -- the same with its decor, per half of a combined one
local decorDens: { [number]: { AnimalService.Den } } = {}
local baseDens: { [number]: { AnimalService.Den } } = {} -- sleeping dens built into a pen design
local floorTiles: { [number]: { [number]: BasePart } } = {} -- per plot, per cell (x * 5 + z), for pools
local busy: { [Player]: boolean } = {}
local signs: { [number]: Model } = {}
local beforeRender: { () -> () } = {} -- LandService lays the bought land before plots are built; AmenityService its amenities
local landChanged: { () -> () } = {}
local combined: { () -> () } = {} -- after two enclosures are combined (VisitService moves boost sparkles)
local landRev = 0 -- goes up whenever paths, enclosures or buildings move (visitors re-read their routes)

local function key(plot: number): string
	return tostring(plot)
end

-- The save the zoo is built from: the owner's, or on a tour the offline keeper's copy.
function PlotService.ZooData(): PlayerData.Data?
	if owner then
		return PlayerData.Get(owner)
	end
	return tourData
end

-- Whose zoo this is (UserId), and their name, owner or offline keeper.
function PlotService.ZooUserId(): number?
	return if owner then owner.UserId else tourHost
end

function PlotService.ZooName(): string?
	return if owner then owner.DisplayName else tourName
end

-- True on a tour server (the keeper is offline; the zoo is look-only).
function PlotService.IsTour(): boolean
	return tourHost ~= nil
end

-- The owner's saved enclosure on a plot, if any.
function PlotService.GetPlot(plot: number): PlayerData.Plot?
	local data = PlotService.ZooData()
	return if data then data.Plots[key(plot)] else nil
end

-- Where the plot's wooden sign stands (visitors keep clear of it), if it has one.
function PlotService.SignAt(plot: number): Vector3?
	local sign = signs[plot]
	return if sign then sign:GetPivot().Position else nil
end

function PlotService.GetOwner(): Player?
	return owner
end

function PlotService.Notify(player: Player, text: string)
	notice:FireClient(player, text)
end

-- Is there a plot with this number? (The starter area's four, and placed enclosures.)
function PlotService.IsOpen(plot: number): boolean
	return ZooPlots.Centres[plot] ~= nil
end

-- The owner's land as ZooLand rules see it.
function PlotService.LandState(): ZooLand.State?
	local data = PlotService.ZooData()
	return if data then ZooLand.FromData(data) else nil
end

function PlotService.LandRev(): number
	return landRev
end

-- Copies the placed enclosures and paths to ZooPlots and to Workspace.ZooPlots' attributes
-- (the client's build mode reads them). Call after any change to them.
function PlotService.SyncLand()
	landRev += 1
	local data = PlotService.ZooData()
	local state = if data then ZooLand.FromData(data) else nil
	ZooPlots.Sync(if state then state.Plots else {})
	if root then
		root:SetAttribute("Placed", if state then ZooLand.EncodePlots(state.Plots) else "")
		root:SetAttribute("Paths", if state then ZooLand.EncodePaths(state.Paths, state.PathStyles, state.PathTurns) else "")
		root:SetAttribute("LandRev", landRev)
	end
end

-- Shows the right prompt text for a plot: build, add an animal, or nothing when full.
function PlotService.UpdatePrompt(plot: number)
	local prompt = prompts[plot]
	if not prompt then
		return
	end
	local saved = PlotService.GetPlot(plot)
	local sign = signs[plot]
	if not saved then
		prompt:SetAttribute("GuestAction", nil)
		prompt:SetAttribute("GuestObject", nil)
		prompt.ObjectText = "Empty plot"
		prompt.ActionText = "Build an enclosure"
		prompt.Enabled = true
		if sign then
			WoodSign.SetText(sign, "Empty plot", "Build here!")
		end
		return
	end
	local pen = PenCatalog.ById[saved.Pen]
	local count, most = AnimalService.Count(plot), PlayerData.Capacity(saved)
	if sign then
		WoodSign.SetText(sign, if pen then pen.ZoneName else "Enclosure", ("%d of %d animals"):format(count, most))
	end
	prompt.ObjectText = ("%s (%d/%d)"):format(if pen then pen.Name else "Enclosure", count, most)
	-- What visitors from other zoos see instead (client Prompts reads these).
	prompt:SetAttribute("GuestAction", "Use bronze token 🥉")
	prompt:SetAttribute("GuestObject", ("%s  ·  x%d for %d min"):format(if pen then pen.Name else "Enclosure", Config.Boost.Multiplier, Config.Boost.Minutes))
	prompt.ActionText = "Add an animal"
	prompt.Enabled = true -- a full enclosure can still spin: the new animal is sold or swapped in
	if count >= most then
		prompt.ActionText = "Spin again"
	end
end

local function makeMarker(plot: number, parent: Instance)
	-- (The green "+" block that stood here is gone: Cam, 16 Dec. The wood sign says it all.)
	local anchor = Instance.new("Part")
	anchor.Name = "BuildHereAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(ZooPlots.Centres[plot] + Vector3.new(0, 3.438, 0))
	anchor.Parent = parent
	local sign = Instance.new("BillboardGui")
	sign.Adornee = anchor
	sign.Name = "BuildHereSign"
	sign.Size = UDim2.new(0, 200, 0, 44)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	sign.MaxDistance = 90
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 248, 231)
	label.TextStrokeColor3 = Color3.fromRGB(92, 64, 51)
	label.TextStrokeTransparency = 0
	label.Text = "Build an enclosure!"
	label.Parent = sign
	sign.Parent = parent
	return sign
end

-- A part's footprint on the ground, as a box for the animals to walk round. Only things an
-- animal would bump into count (not clouds or treetops overhead).
-- climb = a climb block animals can stand on (Cam 17 Dec); anything else is solid where it is.
local function footprint(part: BasePart, ground: number, climb: boolean?, hidden: boolean?): AnimalService.Box?
	local cf, size = part.CFrame, part.Size
	local half = Vector3.new(
		math.abs(cf.RightVector.X) * size.X + math.abs(cf.UpVector.X) * size.Y + math.abs(cf.LookVector.X) * size.Z,
		math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z,
		math.abs(cf.RightVector.Z) * size.X + math.abs(cf.UpVector.Z) * size.Y + math.abs(cf.LookVector.Z) * size.Z
	) / 2
	local p = cf.Position
	local bottom, top = p.Y - half.Y - ground, p.Y + half.Y - ground
	if top <= 0.2 or (part.Transparency >= 1 and not hidden) then
		return nil -- flat on the floor, or an invisible helper box
	end
	return {
		MinX = p.X - half.X,
		MaxX = p.X + half.X,
		MinZ = p.Z - half.Z,
		MaxZ = p.Z + half.Z,
		Bottom = bottom,
		Top = top,
		Climb = climb,
	}
end

-- A lookout platform (Cam, 18 Dec): animals stand on its deck, which covers its whole 2x2
-- footprint, and hop straight up onto it by its ladder or steps. Its roof is built high
-- enough for every animal of its zone, so the roof isn't an obstacle.
local function platformBox(piece: Instance, cell: BasePart, ground: number): AnimalService.Box?
	local deck = piece:GetAttribute("Deck")
	if type(deck) ~= "number" then
		return nil
	end
	local box = footprint(cell, ground, true, true)
	if box then
		local bottom = math.max(0, box.Bottom or 0)
		box.Top = bottom + deck
		box.Step = deck + 0.3
	end
	return box
end

-- A sleeping den on the enclosure floor, for animals to hide in (Cam, 17 Dec). Its doorway is
-- on the piece's front (Config.Animals.DenDoorTurn quarter turns if a model faces another way).
local function denOf(cell: BasePart, ground: number): AnimalService.Den?
	local bottom = cell.Position.Y - cell.Size.Y / 2 - ground
	if math.abs(bottom) > 0.6 then
		return nil -- up on a block: animals only hide in dens on the floor
	end
	local cf = cell.CFrame * CFrame.Angles(0, math.rad(90 * Config.Animals.DenDoorTurn), 0)
	local look = Vector2.new(cf.LookVector.X, cf.LookVector.Z)
	if look.Magnitude < 0.5 then
		return nil
	end
	local zone = cell.Parent and cell.Parent:GetAttribute("Zone")
	return {
		Centre = Vector2.new(cell.Position.X, cell.Position.Z),
		Look = look.Unit,
		Half = math.max(cell.Size.X, cell.Size.Z) / 2,
		Door = if type(zone) == "string" then DenDoors[zone] else nil,
	}
end

-- Puts a hand-built pen kit design on the plot. Returns its parts and the solid boxes.
local function buildDesign(source: Model, plot: number, model: Model): ({ BasePart }, { AnimalService.Box })
	local design = MapBuilder.PlaceDesign(source, plot)
	design.Parent = model
	local ground = ZooPlots.GroundHeight
	local parts, boxes = {}, {}
	for _, inst in design:GetDescendants() do
		if inst:IsA("BasePart") then
			table.insert(parts, inst)
		end
	end
	local dens = {}
	baseDens[plot] = dens
	for _, piece in design:GetChildren() do
		local kind = piece:GetAttribute("Kind")
		if kind == "Den" and piece:IsA("Model") then
			local cell = piece:FindFirstChild("Cell")
			if cell and cell:IsA("BasePart") then
				local den = denOf(cell, ground)
				if den then
					table.insert(dens, den)
				end
			end
		end
		local platCell = if kind == "Platform" then piece:FindFirstChild("Cell") else nil
		if platCell and platCell:IsA("BasePart") then
			local box = platformBox(piece, platCell, ground)
			if box then
				table.insert(boxes, box)
			end
		elseif piece:IsA("Model") and kind ~= nil and not WALK_OVER[kind] then
			for _, part in piece:GetChildren() do
				if part:IsA("BasePart") and part.Name ~= "Cell" then
					local box = footprint(part, ground, kind == "Climb")
					if box then
						table.insert(boxes, box)
					end
				end
			end
		end
	end
	return parts, boxes
end

-- Puts a PenCatalog piece list on the plot, turned to face the plot's visitors' path. One half of
-- a combined enclosure gets the fence that's open to the other half.
local function buildPieces(pen: PenCatalog.Pen, plot: number, model: Model): ({ BasePart }, { AnimalService.Box })
	local centre = ZooPlots.Centres[plot]
	local open = ZooPlots.OpenSide(plot)
	local parts, boxes = {}, {}
	baseDens[plot] = {}
	for _, piece in pen.Pieces do
		local name, at = PenCatalog.PieceAt(piece, centre, ZooPlots.Turns[plot], open, AssetLibrary.Find)
		local template = AssetLibrary.Get(name)
		if template then
			local part = template:Clone()
			part.Anchored = true
			part.CFrame = at
			part.Parent = model
			table.insert(parts, part)
			if piece.Cell then
				local tiles = floorTiles[plot] or {}
				floorTiles[plot] = tiles
				tiles[piece.Cell.X * 5 + piece.Cell.Z] = part
			end
			if piece.Solid then
				local box = footprint(part, centre.Y)
				if box then
					table.insert(boxes, box)
				end
			end
		end
	end
	return parts, boxes
end

-- The plot's frame: centre at floor level, turned so +X faces the visitors' path.
function PlotService.Frame(plot: number): CFrame
	return CFrame.new(ZooPlots.Centres[plot]) * CFrame.Angles(0, math.rad(90 * ZooPlots.Turns[plot]), 0)
end

-- The enclosure fence stands just inside the plot's edge. Pieces on the outer ring of cells
-- are trimmed back to its inner face, so the fence always shows in front of them (Cam, 16 Dec:
-- hay bales on the fence line hid the fence).
local FENCE_INSET = 0.95

-- (Not on the side of a combined enclosure that's open to its other half: open, in the world.)
local function keepInsideFence(piece: Instance, frame: CFrame, cell: BasePart?, open: Vector3)
	local limit = ZooPlots.Size / 2 - FENCE_INSET
	local gap = frame:VectorToObjectSpace(open)
	for _, part in piece:GetDescendants() do
		if not part:IsA("BasePart") or part == cell then
			continue
		end
		local rel = frame:ToObjectSpace(part.CFrame)
		local axes = { rel.RightVector, rel.UpVector, -rel.LookVector }
		local sizes = { part.Size.X, part.Size.Y, part.Size.Z }
		local newSize = { part.Size.X, part.Size.Y, part.Size.Z }
		local shift = Vector3.zero
		for _, frameAxis in { Vector3.xAxis, Vector3.zAxis } do
			-- The part's own axis that lies along this one of the plot's.
			local best, bestDot = 1, 0
			for i, a in axes do
				local d = math.abs(a:Dot(frameAxis))
				if d > bestDot then
					best, bestDot = i, d
				end
			end
			if bestDot < 0.99 then
				continue -- not square to the plot (shouldn't happen): leave it
			end
			local centre = rel.Position:Dot(frameAxis)
			local half = sizes[best] / 2
			local side = gap:Dot(frameAxis)
			local least = if side < -0.5 then -math.huge else -limit
			local most = if side > 0.5 then math.huge else limit
			local lo, hi = math.max(centre - half, least), math.min(centre + half, most)
			if (lo > centre - half + 0.01 or hi < centre + half - 0.01) and hi - lo > 0.2 then
				newSize[best] = hi - lo
				shift += frameAxis * ((lo + hi) / 2 - centre)
			end
		end
		if shift.Magnitude > 0 then
			part.Size = Vector3.new(newSize[1], newSize[2], newSize[3])
			part.CFrame = frame * (CFrame.new(shift) * rel)
		end
	end
end

-- The decor of one plot (one half of a combined enclosure). RenderDecor below tells the animals.
local function renderDecor(plot: number, popItem: DecorKit.Item?)
	local model = plotModels[plot]
	local saved = PlotService.GetPlot(plot)
	if not model then
		return
	end
	local old = model:FindFirstChild("Decor")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	local frame = PlotService.Frame(plot)
	local boxes = table.clone(baseBoxes[plot] or {})
	local dens = table.clone(baseDens[plot] or {})
	local now = Workspace:GetServerTimeNow()
	local items = (if saved then saved.Decor else nil) or {}
	-- Pool blocks replace their cell's floor tile.
	local pools = DecorKit.PoolCells(items)
	-- In a combined enclosure, pools on either side of the join run into each other.
	local openSide = ZooPlots.OpenSide(plot)
	local openTo = if openSide then ZooAreas.PathDirection(openSide) else Vector3.zero
	local other = ZooPlots.OtherHalf(plot)
	local otherSaved = if other then PlotService.GetPlot(other) else nil
	local otherFrame = if other then PlotService.Frame(other) else nil
	local otherPools = if otherSaved then DecorKit.PoolCells(otherSaved.Decor or {}) else {}
	local function poolBeside(at: Vector3): boolean
		if not otherFrame then
			return false
		end
		local p = otherFrame:PointToObjectSpace(at)
		local cx, cz = math.floor((p.X + ZooPlots.Size / 2) / 5), math.floor((p.Z + ZooPlots.Size / 2) / 5)
		return cx >= 0 and cx < 5 and cz >= 0 and cz < 5 and otherPools[cx * 5 + cz] == true
	end
	for k, tile in floorTiles[plot] or {} do
		tile.Transparency = if pools[k] then 1 else 0
		tile.CanCollide = not pools[k]
		tile.CanQuery = not pools[k]
	end
	for _, item in items do
		local info = DecorKit.Info(item.P)
		local template = DecorKit.Model(item.P)
		if not (info and template) then
			warn("[PlotService] Decor piece missing: " .. item.P)
			continue
		end
		local piece = template:Clone()
		local cell = piece:FindFirstChild("Cell") :: BasePart
		piece.PrimaryPart = cell
		cell.CanCollide = false
		cell.CanTouch = false
		for _, part in piece:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
			end
		end
		local placed = frame * DecorKit.LocalCFrame(info, item.X, item.Z, item.L, item.T)
		piece:PivotTo(placed)
		local pool = DecorKit.Pool(item.P)
		if not pool then
			keepInsideFence(piece, frame, cell, openTo)
		end
		if pool then
			cell.CanQuery = true -- so pick up mode can click it
			-- Mud walls on every side without another pool (turn 0 = +Z, 1 = +X, 2 = -Z, 3 = -X).
			local wallTemplate = AssetLibrary.Get(pool.Wall.Name)
			for turn, step in { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } } do
				local nx, nz = item.X + step[1], item.Z + step[2]
				local inside = nx >= 0 and nx < 5 and nz >= 0 and nz < 5
				local joined = if inside then pools[nx * 5 + nz] == true
					else poolBeside((frame * CFrame.new((nx + 0.5) * 5 - ZooPlots.Size / 2, 0, (nz + 0.5) * 5 - ZooPlots.Size / 2)).Position)
				if wallTemplate and not joined then
					local wall = wallTemplate:Clone()
					wall.Anchored = true
					wall.CFrame = placed * CFrame.Angles(0, math.rad(90 * (turn - 1)), 0) * CFrame.new(pool.Wall.Offset)
					wall.Parent = piece
				end
			end
		end
		piece:SetAttribute("Decor", true)
		piece:SetAttribute("P", item.P)
		piece:SetAttribute("X", item.X)
		piece:SetAttribute("Z", item.Z)
		piece:SetAttribute("L", item.L)
		piece:SetAttribute("T", item.T)
		if popItem and popItem == item then
			piece:SetAttribute("PopAt", now)
			for _, part in piece:GetDescendants() do
				if part:IsA("BasePart") and part ~= cell then
					part:SetAttribute("PopAt", now)
					part:SetAttribute("PopFromGround", true)
				end
			end
		end
		if info.Kind == "Den" then
			local den = denOf(cell, ZooPlots.Centres[plot].Y)
			if den then
				table.insert(dens, den)
			end
		end
		if info.Kind == "Platform" then
			local box = platformBox(piece, cell, ZooPlots.Centres[plot].Y)
			if box then
				table.insert(boxes, box)
			end
		elseif not WALK_OVER[info.Kind] then
			for _, part in piece:GetChildren() do
				if part:IsA("BasePart") and part ~= cell then
					local box = footprint(part, ZooPlots.Centres[plot].Y, info.Kind == "Climb")
					if box then
						table.insert(boxes, box)
					end
				end
			end
		end
		piece.Parent = folder
	end
	folder.Parent = model
	decorBoxes[plot], decorDens[plot] = boxes, dens
end

-- (Re)builds the player's decor pieces in a plot's enclosure and tells the animals what to
-- walk round, in both halves if it's a combined one. popItem makes that one piece bounce in.
function PlotService.RenderDecor(plot: number, popItem: DecorKit.Item?)
	renderDecor(plot, popItem)
	local other = ZooPlots.OtherHalf(plot)
	if other and next(floorTiles[other] or {}) then
		renderDecor(other, nil) -- pools: the one next door may gain or lose a mud wall
	end
	local boxes: { AnimalService.Box }, dens: { AnimalService.Den } = {}, {}
	for _, n in ZooPlots.Halves(plot) do
		for _, box in decorBoxes[n] or {} do
			table.insert(boxes, box)
		end
		for _, den in decorDens[n] or {} do
			table.insert(dens, den)
		end
	end
	local lead = ZooPlots.LeadOf(plot)
	AnimalService.SetObstacles(lead, boxes)
	AnimalService.SetDens(lead, dens)
end

-- Rebuilds one plot from the owner's save. With pop, the enclosure bounces in, rippling
-- out from the middle of the plot.
local function renderPlot(plot: number, pop: boolean)
	local old = plotModels[plot]
	if old then
		old:Destroy()
	end
	plotModels[plot] = nil
	prompts[plot] = nil
	signs[plot] = nil
	AnimalService.ClearPen(plot)
	floorTiles[plot] = {}
	decorBoxes[plot], decorDens[plot] = nil, nil
	if not PlotService.IsOpen(plot) then
		return -- still a field (LandService)
	end

	local centre = ZooPlots.Centres[plot]
	local model = Instance.new("Model")
	model.Name = "Plot" .. plot
	-- Stream the whole enclosure in at once so the pop animation sees every piece.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.WorldPivot = CFrame.new(centre)

	-- The plot's sign, a block in from the corner, facing the path. On a built enclosure it hangs
	-- on the fence (outer face 12.19 studs from the middle), never on the path (Cam, 18 Dec); on an
	-- empty plot it stands just inside the edge. Its prompt is on the board: walk up to it.
	-- The second half of a combined enclosure has none: the lead half's sign is for both.
	local isLead = ZooPlots.LeadOf(plot) == plot
	local turn = ZooPlots.Turns[plot]
	local out = ZooAreas.PathDirection(turn)
	local along = ZooAreas.PathDirection(turn + 1)
	local built = PlotService.GetPlot(plot) ~= nil
	if isLead then
		local signAt = centre + out * (ZooPlots.Size / 2 + (if built then 0.05 else -0.7)) - along * 7.5
		local sign, anchor = WoodSign.Build(signAt, out, "Empty plot", "Build here!", false, built)
		sign.Name = "PlotSign"
		sign.Parent = model
		signs[plot] = sign

		local prompt = Instance.new("ProximityPrompt")
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 7 -- close to the sign only (Cam, 22 Dec: it showed from the middle of the path)
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.Parent = anchor
		prompts[plot] = prompt
		prompt.Triggered:Connect(function(player)
			PlotService.OnPrompt(player, plot)
		end)
	end

	-- (No second "Upgrades" prompt any more, Cam 16 Dec: decorating is in the Build menu and
	-- gacha luck is in the gacha box.)

	local saved = PlotService.GetPlot(plot)
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	if saved and pen then
		local design = if pen.Design then MapBuilder.FindDesign(pen.Design) else nil
		local parts, boxes
		if design then
			parts, boxes = buildDesign(design, plot, model)
		else
			parts, boxes = buildPieces(pen, plot, model)
		end
		-- A hand-built pen or a zone enclosure brings its own floor.
		MapBuilder.SetPlotGround(plot, design == nil and not pen.OwnFloor)
		if pop then
			local startAt = Workspace:GetServerTimeNow()
			local reach = ZooPlots.Size / 2 * math.sqrt(2)
			for _, part in parts do
				local flat = Vector3.new(part.Position.X - centre.X, 0, part.Position.Z - centre.Z)
				part:SetAttribute("PopAt", startAt + math.min(1, flat.Magnitude / reach) * POP_SPREAD)
				part:SetAttribute("PopFromGround", true)
			end
			model:SetAttribute("PopAt", startAt)
		end
		model:SetAttribute("Pen", saved.Pen) -- the Build button reads this
		-- A combined enclosure is one big pen, with all its animals in it, run by its lead half.
		local middle, size = ZooPlots.Whole(plot)
		if isLead then
			AnimalService.SetPen(plot, middle, size, boxes, PlayerData.Capacity(saved))
		end
		local water = Config.WaterTanks[pen.Zone]
		if water and isLead then
			-- The coral reef is a water tank (Cam, 20 Dec): see-through blue water filling the
			-- glass walls, and its sea animals swim in it.
			local inner = size - Vector3.new(1, 0, 1)
			local body = Instance.new("Part")
			body.Name = "Water"
			body.Anchored, body.CanCollide, body.CanQuery, body.CanTouch, body.CastShadow = true, false, false, false, false
			body.Material = Enum.Material.SmoothPlastic
			body.Color = water.Colour
			body.Transparency = water.Transparency
			body.Size = Vector3.new(inner.X, water.Depth, inner.Z)
			body.CFrame = CFrame.new(middle + Vector3.new(0, water.Depth / 2, 0))
			body.Parent = model
			local surface = body:Clone()
			surface.Name = "WaterSurface"
			surface.Color = water.Surface
			surface.Transparency = water.SurfaceTransparency
			surface.Size = Vector3.new(inner.X, 0.15, inner.Z)
			surface.CFrame = CFrame.new(middle + Vector3.new(0, water.Depth + 0.05, 0))
			surface.Parent = model
			AnimalService.SetWater(plot, true)
		end
		baseBoxes[plot] = boxes
		model.Parent = root
		plotModels[plot] = model
		PlotService.RenderDecor(plot, nil)
		if isLead then
			for _, id in saved.Animals do
				AnimalService.AddAnimal(plot, id, false)
			end
		end
	else
		MapBuilder.SetPlotGround(plot, true)
		makeMarker(plot, model)
	end

	model.Parent = root
	plotModels[plot] = model
	PlotService.UpdatePrompt(plot)
end

local function renderAll()
	root:SetAttribute("OwnerId", if owner then owner.UserId else 0) -- the client's Build button reads this
	-- Placed enclosures that are gone (another owner, a data reset) come down first.
	for plot, model in table.clone(plotModels) do
		if plot > ZooPlots.FixedCount then
			model:Destroy()
			plotModels[plot] = nil
			AnimalService.ClearPen(plot)
		end
	end
	PlotService.SyncLand()
	for _, fn in beforeRender do
		fn()
	end
	for plot in ZooPlots.Centres do
		renderPlot(plot, false)
	end
end

-- Runs fn whenever the whole zoo is (re)built for a new owner, before the plots are built.
-- LandService lays out the bought land this way; AmenityService puts back the amenities.
function PlotService.SetBeforeRender(fn: () -> ())
	table.insert(beforeRender, fn)
end

-- Takes up the player's paths under a new or moved enclosure (Cam, 17 Dec), coins back.
local function clearPathsUnder(player: Player, data: PlayerData.Data, x: number, z: number)
	local refund = 0
	for _, k in ZooLand.PathsUnderEnclosure(ZooLand.FromData(data), x, z) do
		local i = table.find(data.Paths, k)
		if i then
			table.remove(data.Paths, i)
			local style = ZooLand.PathStyleById[data.PathStyle[k] or Config.Land.DefaultPathStyle]
			refund += if style then style.Price else 0
			data.PathStyle[k] = nil
			data.PathTurn[k] = nil
		end
	end
	if refund > 0 then
		PlayerData.AddCoins(player, refund, "PathRefund")
	end
end

-- The placed enclosures this kind could be combined with (ZooLand.FitEnclosure), leaving out one.
local function matching(data: PlayerData.Data, penId: string, except: number?): { [number]: boolean }
	local same = {}
	if PenCatalog.CanCombine(PenCatalog.ById[penId]) then
		for k, saved in data.Plots do
			local n = tonumber(k)
			if n and n ~= except and saved.At and saved.Pen == penId and not saved.Join and not saved.JoinedTo then
				same[n] = true
			end
		end
	end
	return same
end

-- Moves enclosures' signs to other sides; what's inside stays where it is. The caller syncs the
-- land, then renders them.
local function turnSigns(data: PlayerData.Data, turns: { [number]: number })
	for n, t in turns do
		local saved = data.Plots[key(n)]
		if saved and saved.At then
			saved.Decor = if saved.Decor then DecorKit.StayPut(saved.Decor, t - saved.At.T) else nil
			saved.At = { X = saved.At.X, Z = saved.At.Z, T = t }
		end
	end
end

-- Places a new enclosure on bought land (build mode): corner cell (cx, cz), sign side turn.
-- Returns the new plot number.
function PlotService.PlaceEnclosure(player: Player, penId: unknown, cx: unknown, cz: unknown, turn: unknown): (boolean, any)
	if player ~= owner then
		return false, "Only the zoo's owner can build here."
	end
	local data = PlayerData.Get(player)
	if not data or busy[player] then
		return false, "One moment..."
	end
	local function int(v: unknown): number?
		return if type(v) == "number" and v == v and v % 1 == 0 and math.abs(v) < 1000 then v else nil
	end
	local x, z, t = int(cx), int(cz), int(turn)
	if type(penId) ~= "string" or not x or not z or not t or t < 0 or t > 3 then
		return false, "Something went wrong."
	end
	if not PlayerData.TutorialDone(data) then
		return false, "Finish setting up the starter garden first."
	end
	if not table.find(PenCatalog.Choices(true, PenCatalog.NextZone(data.Plots)), penId) then
		return false, "That enclosure isn't available yet."
	end
	-- Beside a matching one, signs in the way turn round, so the two can be combined.
	local ok, err, facing, turned = ZooLand.FitEnclosure(ZooLand.FromData(data), x, z, t, nil, matching(data, penId))
	if not ok then
		return false, err
	end
	t = facing
	local pen = PenCatalog.ById[penId]
	-- The starter pack (Robux): a free Garden enclosure that comes with its animals.
	local starter = penId == Config.StarterPack.Pen and (data.StarterPack or 0) > 0
	if not starter and not PlayerData.SpendCoins(player, pen.Cost, "Enclosure") then
		return false, ("You need %d coins for this one."):format(pen.Cost)
	end
	busy[player] = true
	clearPathsUnder(player, data, x, z)
	local n = ZooPlots.FixedCount + 1
	while data.Plots[key(n)] do
		n += 1
	end
	data.Plots[key(n)] = { Pen = penId, Animals = {}, At = { X = x, Z = z, T = t } }
	if starter then
		data.StarterPack -= 1
		local saved = data.Plots[key(n)]
		for _, id in Config.StarterPack.Animals do
			for _, a in AnimalCatalog do
				if a.Id == id and #saved.Animals < Config.MaxAnimalsPerPen then
					table.insert(saved.Animals, id)
					table.insert(data.Animals, { Id = id, Rarity = a.Rarity })
				end
			end
		end
	end
	data.UsedBuild = true
	turnSigns(data, turned)
	PlotService.SyncLand()
	for _, fn in landChanged do
		fn()
	end
	for other in turned do
		renderPlot(other, false)
	end
	renderPlot(n, true)
	PlayerData.Refresh(player)
	busy[player] = nil
	return true, n
end

-- Moves a placed enclosure, animals, decor and all, to a new spot on bought land (free). A
-- combined one moves and turns as one; the spot is its lead half's.
function PlotService.MoveEnclosure(player: Player, plotArg: unknown, cx: unknown, cz: unknown, turn: unknown): (boolean, string?)
	if player ~= owner then
		return false, "Only the zoo's owner can build here."
	end
	local data = PlayerData.Get(player)
	local function int(v: unknown): number?
		return if type(v) == "number" and v == v and v % 1 == 0 and math.abs(v) < 1000 then v else nil
	end
	local plot, x, z, t = int(plotArg), int(cx), int(cz), int(turn)
	plot = if plot then ZooPlots.LeadOf(plot) else nil
	local saved = if data and plot then data.Plots[key(plot)] else nil
	if not data or not saved or not saved.At or not plot or not x or not z or not t or t < 0 or t > 3 then
		return false, "Only enclosures on your own land can be moved."
	end
	if busy[player] then
		return false, "One moment..."
	end
	local state = ZooLand.FromData(data)
	local ok, err
	local turned: { [number]: number } = {}
	if saved.Join then
		ok, err = ZooLand.CheckMove(state, plot, x, z, t)
	else
		ok, err, t, turned = ZooLand.FitEnclosure(state, x, z, t, plot, matching(data, saved.Pen, plot))
	end
	if not ok then
		return false, err
	end
	busy[player] = true
	turnSigns(data, turned)
	clearPathsUnder(player, data, x, z)
	local second = saved.Join
	local other = if second then data.Plots[key(second)] else nil
	if second and other then
		local to = ZooLand.SecondAt(state.Plots[plot], state.Plots[second], x, z, t)
		clearPathsUnder(player, data, to.X, to.Z)
		other.At = { X = to.X, Z = to.Z, T = to.T }
	end
	saved.At = { X = x, Z = z, T = t }
	PlotService.SyncLand()
	for _, fn in landChanged do
		fn()
	end
	for n in turned do
		renderPlot(n, false)
	end
	if second then
		renderPlot(second, true)
	end
	renderPlot(plot, true)
	busy[player] = nil
	return true, nil
end

-- Combines two matching enclosures that stand side by side into one (Nikki and Cam, 30 Dec): the
-- fence between them comes down, and the animals of both share the whole of it. The lead half
-- keeps its sign. Costs PenCatalog.CombineCost.
function PlotService.Combine(player: Player, lead: number, second: number): (boolean, string?)
	if player ~= owner then
		return false, "Only the zoo's owner can build here."
	end
	local data = PlayerData.Get(player)
	if not data or busy[player] then
		return false, "One moment..."
	end
	local ok, err = ZooLand.CheckCombine(ZooLand.FromData(data), lead, second)
	if not ok then
		return false, err
	end
	local a, b = data.Plots[key(lead)], data.Plots[key(second)]
	local pen = PenCatalog.ById[a.Pen]
	if a.Pen ~= b.Pen or not pen then
		return false, "Only two of the same enclosure can be combined."
	end
	if not PenCatalog.CanCombine(pen) then
		return false, "Combining isn't ready for this enclosure yet."
	end
	local cost = PenCatalog.CombineCost(pen)
	if not PlayerData.SpendCoins(player, cost, "Combine") then
		return false, ("You need %s coins to combine these."):format(Economy.Format(cost))
	end
	busy[player] = true
	-- A gacha animal still waiting for a choice in either is released for its usual coins.
	for _, saved in { a, b } do
		if saved.Waiting then
			for _, animal in AnimalCatalog do
				if animal.Id == saved.Waiting then
					PlayerData.AddCoins(player, Economy.SellValue(animal.Rarity), "SellAnimal")
				end
			end
			saved.Waiting = nil
		end
	end
	for _, id in b.Animals do
		table.insert(a.Animals, id)
	end
	b.Animals = {}
	b.AutoSell = nil
	a.Join, b.JoinedTo = second, lead
	-- Visitors' boosts (and an old gift's lucky rolls) on the second half carry on for the whole.
	local leadKey, secondKey = key(lead), key(second)
	for _, boosts in { data.Boosts, data.PendingBoosts } do
		if boosts[secondKey] then
			boosts[leadKey] = math.max(boosts[leadKey] or 0, boosts[secondKey])
			boosts[secondKey] = nil
		end
	end
	if data.LuckyRolls and data.LuckyRolls.Plot == secondKey then
		data.LuckyRolls.Plot = leadKey
	end
	PlotService.SyncLand()
	renderPlot(second, true)
	renderPlot(lead, true)
	for _, fn in combined do
		fn()
	end
	PlayerData.Refresh(player)
	busy[player] = nil
	return true, nil
end

function PlotService.OnCombined(fn: () -> ())
	table.insert(combined, fn)
end

-- Runs fn after enclosures are placed or taken down (LandService re-lays the grass).
function PlotService.OnLandChanged(fn: () -> ())
	table.insert(landChanged, fn)
end

-- Visitors from other zoos use an enclosure's sign to spend their bronze token (VisitService).
local guestPrompt: ((Player, number) -> ())? = nil
function PlotService.SetGuestPrompt(fn: (Player, number) -> ())
	guestPrompt = fn
end

function PlotService.OnPrompt(player: Player, plot: number)
	if player ~= owner then
		if PlotService.ZooData() and guestPrompt and PlotService.GetPlot(plot) then
			guestPrompt(player, plot)
			return
		end
		local name = PlotService.ZooName()
		PlotService.Notify(player, if name then ("This is %s's zoo."):format(name) else "Loading the zoo...")
		return
	end
	local saved = PlotService.GetPlot(plot)
	if not saved then
		plotPrompt:FireClient(player, plot, "Build")
	else
		plotPrompt:FireClient(player, plot, "Gacha", saved.Pen)
	end
end

-- Player picked an enclosure in the build menu.
local function onBuildPen(player: Player, plot: unknown, penId: unknown): (boolean, string?)
	if player ~= owner then
		return false, "Only the zoo's owner can build here."
	end
	if type(plot) ~= "number" or ZooPlots.Centres[plot] == nil or type(penId) ~= "string" or not PlotService.IsOpen(plot) then
		return false, "Something went wrong."
	end
	local current = PlayerData.Get(player)
	if not table.find(PenCatalog.Choices(current ~= nil and PlayerData.TutorialDone(current), if current then PenCatalog.NextZone(current.Plots) else 1), penId) then
		return false, "That enclosure isn't available yet."
	end
	local data = PlayerData.Get(player)
	if not data or busy[player] then
		return false, "One moment..."
	end
	if data.Plots[key(plot)] then
		return false, "This plot already has an enclosure."
	end
	local pen = PenCatalog.ById[penId]
	if not PlayerData.SpendCoins(player, pen.Cost, "Enclosure") then
		return false, ("You need %d coins for this one."):format(pen.Cost)
	end
	busy[player] = true
	data.Plots[key(plot)] = { Pen = penId, Animals = {} }
	renderPlot(plot, true)
	busy[player] = nil
	return true, nil
end

-- Takes an enclosure down (Cam, 16 Dec). Its decor is refunded and a waiting gacha animal
-- is released for its usual coins. Its animals go to the Animal House if the zoo has one
-- (up to Config.Storage.Max animals stored), and any that don't fit are released into the
-- wild. The plot goes back to an empty plot. Returns what happened, for the toast.
function PlotService.RemoveEnclosure(player: Player, plot: number): (boolean, any)
	if player ~= owner then
		return false, "Only the zoo's owner can do that."
	end
	plot = ZooPlots.LeadOf(plot) -- a combined one comes down whole
	local data = PlayerData.Get(player)
	local saved = if data then data.Plots[key(plot)] else nil
	if not data or not saved or busy[player] then
		return false, "There's no enclosure there."
	end
	busy[player] = true
	local second = saved.Join
	local other = if second then data.Plots[key(second)] else nil
	local refund = 0
	for _, decor in { saved.Decor or {}, if other then other.Decor or {} else {} } do
		for _, item in decor do
			local info = DecorKit.Info(item.P)
			if info then
				refund += math.floor(info.Price * Config.Decor.RefundShare)
			end
		end
	end
	local rarityById: { [string]: string } = {}
	for _, a in AnimalCatalog do
		rarityById[a.Id] = a.Rarity
	end
	if saved.Waiting then
		refund += Config.Gacha.ReleaseValue[rarityById[saved.Waiting] or "Common"] or 0
		saved.Waiting = nil
	end
	local hasHouse = false
	for _, item in data.Amenities do
		hasHouse = hasHouse or item.K == "AnimalHouse"
	end
	local stored, released = 0, 0
	for _, id in saved.Animals do
		if hasHouse and #data.Storage < Config.Storage.Max then
			table.insert(data.Storage, { Id = id, Rarity = rarityById[id] or "Common" })
			stored += 1
		else
			released += 1
		end
	end
	data.Plots[key(plot)] = nil
	if second then
		data.Plots[key(second)] = nil
	end
	if refund > 0 then
		PlayerData.AddCoins(player, refund, "RemoveEnclosure")
	end
	if saved.At then
		-- A placed enclosure goes completely, back to grass (starter plots go back to empty plots).
		PlotService.SyncLand()
		for _, fn in landChanged do
			fn()
		end
	end
	renderPlot(plot, false)
	if second then
		renderPlot(second, false)
	end
	PlayerData.Refresh(player)
	busy[player] = nil
	return true, { Stored = stored, Released = released, Refund = refund }
end

-- Moves an animal from the Animal House into an enclosure of its own zone with room.
function PlotService.FromAnimalHouse(player: Player, plot: number, index: number): (boolean, string?)
	if player ~= owner then
		return false, "Only the zoo's owner can do that."
	end
	plot = ZooPlots.LeadOf(plot)
	local data = PlayerData.Get(player)
	local saved = if data then data.Plots[key(plot)] else nil
	local pen = if saved then PenCatalog.ById[saved.Pen] else nil
	local entry = if data then data.Storage[index] else nil
	if not data or not saved or not pen or not entry then
		return false, "Something went wrong."
	end
	if #saved.Animals >= PlayerData.Capacity(saved) then
		return false, "This enclosure is full."
	end
	local zone: string? = nil
	for _, a in AnimalCatalog do
		if a.Id == entry.Id then
			zone = a.Zone
		end
	end
	if zone ~= pen.Zone then
		return false, "That animal lives in a different kind of enclosure."
	end
	table.remove(data.Storage, index)
	table.insert(saved.Animals, entry.Id)
	AnimalService.AddAnimal(plot, entry.Id, true)
	PlotService.UpdatePrompt(plot)
	PlayerData.Refresh(player)
	return true, nil
end

local function claimZoo(player: Player)
	if owner ~= nil or tourHost ~= nil or player.Parent == nil then
		return
	end
	owner = player
	renderAll()
	PlayerData.ResumeVip(player) -- a paid VIP's time runs again in their own zoo
end

local function watchPlayer(player: Player)
	if player:GetAttribute("DataLoaded") then
		claimZoo(player)
	else
		player:GetAttributeChangedSignal("DataLoaded"):Once(function()
			claimZoo(player)
		end)
	end
end

-- Makes this a tour server for an offline keeper's zoo. Call before Start, so no guest
-- claims the zoo; then ShowTour once their save has been read.
function PlotService.SetTour(userId: number)
	tourHost = userId
	Workspace:SetAttribute("TourHost", userId)
end

function PlotService.ShowTour(data: PlayerData.Data, name: string)
	tourData = data
	tourName = name
	Workspace:SetAttribute("ZooOwnerName", name)
	renderAll()
end

-- Rebuilds every plot from the owner's save (after a data reset, for example).
function PlotService.Refresh(player: Player)
	if player == owner then
		renderAll()
	end
end

function PlotService.Start()
	root = Instance.new("Folder")
	root.Name = "ZooPlots"
	root.Parent = Workspace

	buildPen.OnServerInvoke = onBuildPen
	renderAll() -- empty plots until someone's zoo loads

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(watchPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		if player ~= owner then
			return
		end
		owner = nil
		renderAll()
		-- Hand the zoo to whoever else is here.
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute("DataLoaded") then
				claimZoo(other)
				break
			end
		end
	end)
end

return PlotService
