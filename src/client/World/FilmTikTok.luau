--!strict
-- Films the TikTok footage by itself (Cam, 30 Dec), Studio only: see shared/StoreVideo for how to
-- turn it on. The shots are in shared/TikTokScenes and the zoos in server/StudioTools/TikTokZoos.
--
-- Only an upright 9:16 strip down the middle of the game view is filmed. Black bars cover the rest,
-- so the recorder can be lined up with it. Before each shot the strip goes pink with the shot's
-- name: that's where the recording is cut. No clicks or typing are needed.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local DenDoors = require(Shared:WaitForChild("DenDoors"))
local StoreVideo = require(Shared:WaitForChild("StoreVideo"))
local TikTokScenes = require(Shared:WaitForChild("TikTokScenes"))
local ZooPlots = require(Shared:WaitForChild("ZooPlots"))
local UI = script.Parent.Parent:WaitForChild("UI")

local FilmTikTok = {}

local WARM_UP = 100 -- seconds for visitors to spread out
local PINK = Color3.fromRGB(255, 0, 255)
local SMOOTH = 30 -- frames a second; Studio drops to 15 when another window is in front

type View = TikTokScenes.View
type Place = { N: number, X: number, Z: number, T: number, Pen: string }

local view: View = { At = Vector3.new(0, 95, 70), Look = Vector3.new(0, 0, -52), Fov = 58 }
local slate: TextLabel

-- Visitors in the camera's way disappear (on this screen only): any about to fill the picture, and,
-- in a scene, any standing between the camera and the enclosure.
local stage: CFrame? = nil -- the enclosure being filmed
local unseen: { [BasePart]: boolean } = {}

local function clearVisitors()
	local folder = Workspace:FindFirstChild("Visitors")
	for _, visitor in (if folder then folder:GetChildren() else {}) do
		if visitor:IsA("BasePart") then
			local gone: boolean = (visitor.Position - view.At).Magnitude < 6
			if stage then
				local at = stage:PointToObjectSpace(visitor.Position) -- +X is the visitors' side
				gone = gone or (at.X > 9 and at.X < 32 and math.abs(at.Z) < 14)
			end
			if gone ~= (unseen[visitor] == true) then
				if gone then
					unseen[visitor] = true
				else
					unseen[visitor] = nil
				end
				visitor.LocalTransparencyModifier = if gone then 1 else 0
				for _, d in visitor:GetDescendants() do
					if d:IsA("BasePart") then
						d.LocalTransparencyModifier = if gone then 1 else 0
					elseif d:IsA("LayerCollector") then
						d.Enabled = not gone
					end
				end
			end
		end
	end
end

-- Never quite stops, so a shot can be cut anywhere.
local function ease(t: number): number
	return t + (t * t * (3 - 2 * t) - t) * 0.6
end

local function between(a: View, b: View, t: number): View
	local k = ease(math.clamp(t, 0, 1))
	return { At = a.At:Lerp(b.At, k), Look = a.Look:Lerp(b.Look, k), Fov = a.Fov + (b.Fov - a.Fov) * k }
end

local function run(seconds: number, step: (number) -> ())
	local t = 0
	while t < seconds do
		step(t)
		t += RunService.RenderStepped:Wait()
	end
	step(seconds)
end

local function framesPerSecond(seconds: number): number
	local started = os.clock()
	local frames = 0
	while os.clock() - started < seconds do
		RunService.RenderStepped:Wait()
		frames += 1
	end
	return frames / (os.clock() - started)
end

local function waitUntilSmooth()
	local name = slate.Text
	local started = os.clock()
	local fps = framesPerSecond(0.5)
	while fps < SMOOTH and os.clock() - started < 120 do
		slate.Text = ("Click this window:\nonly %d frames a second"):format(fps)
		fps = framesPerSecond(1)
	end
	slate.Text = name
end

local function shot(name: string, first: View, settle: number, play: () -> ())
	slate.Text = name
	slate.Visible = true
	view = first
	task.wait(settle)
	waitUntilSmooth()
	task.wait(0.2)
	local started = os.clock()
	local frames, playing = 0, true
	task.spawn(function()
		while playing do
			RunService.RenderStepped:Wait()
			frames += 1
		end
	end)
	slate.Visible = false
	local ok, err = pcall(play)
	playing = false
	slate.Visible = true
	local took = os.clock() - started
	if not ok then
		warn(("[TikTok] %s: %s"):format(name, tostring(err)))
	end
	print(("[TikTok] %s: %.2f s, %d frames a second"):format(name, took, frames / took))
	if frames / took < SMOOTH then
		warn(("[TikTok] %s is choppy: film it again"):format(name))
	end
end

-- The trees out in the fields stand somewhere new every time: takes away any near the camera's
-- way (on this screen only).
local function clearTrees(a: View, b: View)
	local folder = Workspace:FindFirstChild("FarTrees")
	for _, tree in (if folder then folder:GetChildren() else {}) do
		if tree:IsA("BasePart") then
			local room = math.max(tree.Size.X, tree.Size.Z) * 0.75 + 4
			for i = 0, 10 do
				local p = between(a, b, i / 10)
				local gone = false
				for k = 0, 9 do
					gone = gone or ((p.At:Lerp(p.Look, k / 10) - tree.Position) * Vector3.new(1, 0, 1)).Magnitude < room
				end
				if gone then
					tree:Destroy()
					break
				end
			end
		end
	end
end

local function flight(f: TikTokScenes.Flight)
	clearTrees(f.From, f.To)
	shot(f.Name, f.From, 1.5, function()
		run(f.Seconds, function(t)
			view = between(f.From, f.To, t / f.Seconds)
		end)
	end)
end

-- Scenes ------------------------------------------------------------------------

local function plan(): { [string]: Place }
	local text = Workspace:GetAttribute("FilmPlan")
	while type(text) ~= "string" do
		task.wait(0.5)
		text = Workspace:GetAttribute("FilmPlan")
	end
	return (HttpService:JSONDecode(text :: string) :: any).Pens
end

-- The enclosure's own frame: +X is the side its visitors stand on.
local function frameOf(place: Place): CFrame
	return CFrame.new(place.X, ZooPlots.GroundHeight, place.Z) * CFrame.Angles(0, math.rad(90 * place.T), 0)
end

local function inPen(frame: CFrame, v: Vector3): Vector3 -- v = (R, Y, D)
	return frame * Vector3.new(v.Z, v.Y, -v.X)
end

local function viewIn(frame: CFrame, v: View): View
	return { At = inPen(frame, v.At), Look = inPen(frame, v.Look), Fov = v.Fov }
end

-- The dark doorway with two eyes that AnimalService shows while an animal is in its den.
local function makeEyes(den: BasePart, theme: string): (Folder, { BasePart })
	local folder = Instance.new("Folder")
	local door = (DenDoors :: any)[theme] or { W = 1.875, H = 2.188, Front = 0 }
	local look = den.CFrame.LookVector
	local ground = ZooPlots.GroundHeight
	local y = if door.Round then ground + (door.Y or door.H / 2) else ground + door.H / 2
	local half = math.max(den.Size.X, den.Size.Z) / 2
	local at = Vector3.new(den.Position.X, y, den.Position.Z) + look * (half - door.Front - 0.12)
	local function piece(shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, cf: CFrame): BasePart
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Shape, p.Size, p.Color, p.Material, p.CFrame = shape, size, color, material, cf
		p.Parent = folder
		return p
	end
	local dark, flat = Color3.fromRGB(12, 9, 8), CFrame.lookAt(at, at + look)
	if door.Round then
		local r = door.R or door.W / 2
		piece(Enum.PartType.Cylinder, Vector3.new(0.1, r * 2, r * 2), dark, Enum.Material.SmoothPlastic, flat * CFrame.Angles(0, math.rad(90), 0))
	else
		piece(Enum.PartType.Block, Vector3.new(door.W, door.H, 0.1), dark, Enum.Material.SmoothPlastic, flat)
	end
	local eyes = {}
	local size = math.clamp(door.W * 0.3, 0.4, 0.75)
	local side = Vector3.new(-look.Z, 0, look.X)
	for _, s in { -1, 1 } do
		local p = at + side * (size * 0.62 * s) + look * 0.06
		local cf = CFrame.lookAt(p, p + look)
		table.insert(eyes, piece(Enum.PartType.Ball, Vector3.one * size, Color3.fromRGB(255, 246, 214), Enum.Material.Neon, cf))
		table.insert(eyes, piece(Enum.PartType.Ball, Vector3.one * size * 0.5, Color3.fromRGB(40, 28, 24), Enum.Material.SmoothPlastic, cf * CFrame.new(0, -size * 0.05, -size * 0.3)))
	end
	return folder, eyes
end

local function scene(s: TikTokScenes.Scene, place: Place?)
	if not place then
		warn("[TikTok] No enclosure for " .. s.Name)
		return
	end
	local ModelView = require(UI:WaitForChild("ModelView")) :: any
	local frame = frameOf(place)
	local folder = Instance.new("Folder")
	folder.Name = "TikTokActors"
	local ids = {}
	for _, actor in s.Actors do
		table.insert(ids, actor.Id)
	end
	ModelView.Load(ids)

	-- The enclosure's own animals step out (on this screen only), so there's room.
	local pens = Workspace:FindFirstChild("ZooAnimals")
	local own = pens and pens:FindFirstChild("Plot" .. place.N .. "Animals")
	local hidden: { BasePart } = {}
	for _, d in (if own then own:GetDescendants() else {}) do
		if d:IsA("BasePart") then
			table.insert(hidden, d)
		end
	end
	-- So do any trees and planters between the camera and the enclosure.
	local decor = Workspace:FindFirstChild("ZooDecor")
	for _, d in (if decor then decor:GetDescendants() else {}) do
		if d:IsA("BasePart") then
			local at = frame:PointToObjectSpace(d.Position)
			local half = math.max(d.Size.X, d.Size.Z) / 2
			if at.X > 11 and at.X - half < s.From.At.Z + 1 and math.abs(at.Z + s.From.At.X) < half + 2.5 then
				table.insert(hidden, d)
			end
		end
	end
	local shadows: { [BasePart]: boolean } = {}
	for _, part in hidden do
		shadows[part] = part.CastShadow
	end
	local function hide(on: boolean)
		for _, part in hidden do
			part.LocalTransparencyModifier = if on then 1 else 0
			part.CastShadow = not on and shadows[part]
		end
	end
	hide(true)

	local cast: { { Part: BasePart, Actor: TikTokScenes.Actor } } = {}
	for _, actor in s.Actors do
		local template = ModelView.Template(actor.Id) :: BasePart?
		if template then
			local part = template:Clone()
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
			part.Parent = folder
			table.insert(cast, { Part = part, Actor = actor })
		else
			warn(("[TikTok] %s: no model for %s"):format(s.Name, actor.Id))
		end
	end
	local eyes: { BasePart } = {}
	local eyeFolder: Folder? = nil
	if s.Eyes then
		local theme = string.gsub(place.Pen, "_Enclosure$", "")
		for _, d in Workspace:GetDescendants() do
			if d.Name == "Cell" and d:IsA("BasePart") and d.Parent and d.Parent.Name == theme .. "_Den"
				and (d.Position - frame.Position).Magnitude < 18 then
				eyeFolder, eyes = makeEyes(d, theme)
				;(eyeFolder :: Folder).Parent = folder
				break
			end
		end
	end
	folder.Parent = Workspace

	local function pose(t: number)
		for _, c in cast do
			local p = c.Actor.At(t)
			local part = c.Part
			local at = inPen(frame, Vector3.new(p.R, p.Y + part.Size.Y / 2, p.D))
			-- Turn 0 looks along the enclosure's +X.
			local a = math.rad(p.Turn)
			local face = frame:VectorToWorldSpace(Vector3.new(math.cos(a), 0, -math.sin(a)))
			local sway = if c.Actor.Swims then CFrame.Angles(math.sin(t * 1.1) * 0.06, 0, math.sin(t * 1.3) * 0.08) else CFrame.identity
			part.CFrame = CFrame.new(at) * CFrame.Angles(0, math.atan2(face.X, face.Z) + Config.ModelFacingYaw, 0) * sway
			local e = s.Eyes
			if e then
				part.LocalTransparencyModifier = if t < e.Till then 1 else 0
			end
		end
		local e = s.Eyes
		if e and eyeFolder then
			local shut = false
			for _, blink in e.Blinks do
				shut = shut or (t >= blink and t < blink + 0.14)
			end
			for _, eye in eyes do
				eye.Transparency = if shut then 1 else 0
			end
			eyeFolder.Parent = if t < e.Till then folder else nil
		end
	end
	pose(0)
	stage = frame
	local from, to = viewIn(frame, s.From), viewIn(frame, s.To)
	clearTrees(from, to)
	shot(s.Name, from, 2, function()
		run(s.Seconds, function(t)
			pose(t)
			view = between(from, to, t / s.Seconds)
		end)
	end)
	if eyeFolder then
		eyeFolder:Destroy()
	end
	folder:Destroy()
	stage = nil
	hide(false)
end

-- Crates --------------------------------------------------------------------------

local function drop(d: TikTokScenes.Drop, place: Place?)
	if not place then
		warn("[TikTok] No enclosure for " .. d.Name)
		return
	end
	local GachaMenu = require(UI:WaitForChild("GachaMenu")) :: any
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local frame = frameOf(place)
	local from = viewIn(frame, { At = Vector3.new(3, 15, 25), Look = Vector3.new(0, 2.5, 0), Fov = 50 })
	local to = viewIn(frame, { At = Vector3.new(0, 11, 20), Look = Vector3.new(0, 2.5, 0), Fov = 50 })
	clearTrees(from, to)
	shot(d.Name, from, 1.5, function()
		for i = 1, #d.Ids do
			GachaMenu.Open(place.N, place.Pen)
			local popup = gui:WaitForChild("GachaMenu", 5)
			assert(popup, "the crate menu didn't open")
			task.wait(if i == 1 then 1 else 0.6)
			local waited, asked = 0, 0
			while popup.Parent and waited < 40 do
				if asked < 4 and waited >= asked then -- again for 3 seconds, in case it wasn't ready
					asked += 1
					popup:SetAttribute("FilmSpin", asked)
				end
				waited += task.wait()
			end
			if popup.Parent then
				popup:Destroy()
				error("the crate didn't finish")
			end
			if i < #d.Ids then
				task.wait(1.2)
			end
		end
		run(4, function(t) -- it bounces into its enclosure
			view = between(from, to, t / 4)
		end)
	end)
end

-- Trying out the recorder: pink fills the strip exactly, a crate card, the frame rate and a thud.
local function check()
	slate.AnchorPoint = Vector2.new(0.5, 1)
	slate.Position = UDim2.fromScale(0.5, 1)
	slate.Size = UDim2.fromScale(slate.Size.X.Scale, 0.25)
	local Crate = require(UI:WaitForChild("Crate")) :: any
	local Sounds = require(UI:WaitForChild("Sounds")) :: any
	local card = Instance.new("Frame")
	card.BackgroundTransparency = 1
	card.Size = UDim2.fromScale(0.5, 0.5)
	card.SizeConstraint = Enum.SizeConstraint.RelativeYY
	card.Parent = slate
	Crate.View(card)
	task.spawn(function()
		while true do
			slate.Text = ("\nRecorder check:\n%d frames a second"):format(framesPerSecond(1))
		end
	end)
	task.spawn(function()
		while true do
			Sounds.Build("PlaceDecor")
			task.wait(0.5)
		end
	end)
	local a: View = { At = Vector3.new(-14, 30, 30), Look = Vector3.new(4, 3, -40), Fov = 50 }
	local b: View = { At = Vector3.new(6, 20, 14), Look = Vector3.new(4, 3, -46), Fov = 50 }
	while true do
		run(5, function(t)
			view = between(a, b, t / 5)
		end)
		run(5, function(t)
			view = between(b, a, t / 5)
		end)
	end
end

function FilmTikTok.Start()
	if not StoreVideo.TikTok() then
		return
	end
	local mode = StoreVideo.Mode()
	local player = Players.LocalPlayer
	local camera = Workspace.CurrentCamera
	local gui = Instance.new("ScreenGui")
	gui.Name = "FilmSlate"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	slate = Instance.new("TextLabel")
	slate.AnchorPoint = Vector2.new(0.5, 0)
	slate.Position = UDim2.fromScale(0.5, 0)
	slate.BackgroundColor3 = PINK
	slate.BorderSizePixel = 0
	slate.Font = Enum.Font.FredokaOne
	slate.TextSize = 28
	slate.TextWrapped = true
	slate.TextColor3 = Color3.new(1, 1, 1)
	slate.Text = "Getting ready"
	slate.Parent = gui
	local bars = {}
	for i = 1, 2 do
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.BackgroundColor3 = Color3.new()
		bar.BorderSizePixel = 0
		bar.AnchorPoint = Vector2.new(i - 1, 0)
		bar.Position = UDim2.fromScale(i - 1, 0)
		bar.ZIndex = 2
		bar.Parent = gui
		bars[i] = bar
	end
	local function fit()
		local size = camera.ViewportSize
		local wide = StoreVideo.Frame(size).X / size.X
		slate.Size = UDim2.new(wide, 0, slate.Size.Y.Scale, 0)
		for _, bar in bars do
			bar.Size = UDim2.fromScale((1 - wide) / 2, 1)
		end
	end
	slate.Size = UDim2.fromScale(1, 1)
	fit()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	gui.Parent = player:WaitForChild("PlayerGui")

	task.spawn(function()
		while not player.Character do
			task.wait(0.2)
		end
		task.wait(3) -- every screen has been made by now
		local HideUi = require(UI:WaitForChild("HideUi")) :: any
		HideUi.Hide(true)
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", false)
		end)
		-- After everything else has moved the camera; a crate opening keeps its own.
		RunService:BindToRenderStep("FilmTikTok", Enum.RenderPriority.Last.Value, function()
			local cam = Workspace.CurrentCamera
			if not cam or Workspace:GetAttribute("RevealStage") then
				return
			end
			clearVisitors()
			cam.CameraType = Enum.CameraType.Scriptable
			cam.FieldOfView = view.Fov
			cam.CFrame = CFrame.lookAt(view.At, view.Look)
			cam.Focus = CFrame.new(view.Look)
		end)
		-- The player's character waits out of sight, under the middle of the zoo.
		task.spawn(function()
			while true do
				local character = player.Character
				local rootPart = character and character:FindFirstChild("HumanoidRootPart")
				if character and rootPart and rootPart:IsA("BasePart") then
					rootPart.Anchored = true
					character:PivotTo(CFrame.new(0, -20, -50))
				end
				task.wait(1)
			end
		end)
		if mode == "TikTokCheck" then
			check() -- until Stop is pressed
		end
		local places = plan()
		for left = WARM_UP, 1, -1 do
			slate.Text = ("%s\nFilling the zoo with visitors: %d"):format(mode, left)
			task.wait(1)
		end
		local flights: { TikTokScenes.Flight } = TikTokScenes.Flights[mode :: string] or {}
		for _, f in flights do
			flight(f)
		end
		if mode == "TikTok1" then
			for _, s in TikTokScenes.Scenes do
				scene(s, places[s.Pen])
			end
		elseif mode == "TikTok3" then
			for _, d in TikTokScenes.Drops do
				drop(d, places[d.Name])
			end
		end
		slate.Text = "Done"
		slate.Visible = true
		print("[TikTok] Done")
	end)
end

return FilmTikTok
