--!strict
-- Films the store page's gameplay video (Cam, 24 Dec), Studio only: see shared/StoreVideo for
-- how to turn it on. Everything in shot is the real game (the real building, crates, animals
-- and visitors); this only moves the camera, presses the buttons and hides the rest of the UI.
--
-- It waits for the zoo to fill with visitors, then plays every shot, a few of them more than
-- once so there's a choice. Before each shot the screen goes pink with the shot's name on it:
-- that's where to cut the recording. Clicking or typing isn't needed at any point.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StoreVideo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StoreVideo"))

local Film = {}

local WARM_UP = 150 -- seconds for visitors to fill the zoo
local TEST_WARM_UP = 100 -- sooner than this they are all still at the first few enclosures
local BREAK = 20 -- seconds of pink halfway, to start a new recording
local SLATE = 0.5 -- seconds of pink before each shot
local PINK = Color3.fromRGB(255, 0, 255)

type Pose = { At: Vector3, Look: Vector3, Fov: number }

local pose: Pose = { At = Vector3.new(-34, 38, 34), Look = Vector3.new(4, 3, -40), Fov = 42 }
local slate: TextLabel
local seat = CFrame.new(0, -20, -50) -- where the player's character waits, under the zoo

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- Eases in and out a little, but never quite stops, so shots can be cut anywhere.
local function ease(t: number): number
	return t + (t * t * (3 - 2 * t) - t) * 0.6
end

-- A straight move from one pose to another.
local function between(a: Pose, b: Pose, t: number): Pose
	local k = ease(math.clamp(t, 0, 1))
	return { At = a.At:Lerp(b.At, k), Look = a.Look:Lerp(b.Look, k), Fov = a.Fov + (b.Fov - a.Fov) * k }
end

-- Visitors can walk through each other when they meet. Counts the pairs that do near the camera,
-- so the cleanest take can be picked from the Output.
local function overlaps(): number
	local folder = Workspace:FindFirstChild("Visitors")
	local near: { BasePart } = {}
	for _, part in (if folder then folder:GetChildren() else {}) do
		if part:IsA("BasePart") and (part.Position - pose.At).Magnitude < 55 then
			table.insert(near, part)
		end
	end
	local count = 0
	for i = 1, #near do
		for j = i + 1, #near do
			local a, b = near[i], near[j]
			local gap = (a.Position - b.Position) * Vector3.new(1, 0, 1)
			if gap.Magnitude < (math.min(a.Size.X, a.Size.Z) + math.min(b.Size.X, b.Size.Z)) / 2 then
				count += 1
			end
		end
	end
	return count
end

-- The trees out in the fields stand somewhere new every time. Takes away any that would block
-- the camera on its way from a to b (on this screen only).
local function clearTrees(a: Pose, b: Pose)
	local folder = Workspace:FindFirstChild("FarTrees")
	for _, tree in (if folder then folder:GetChildren() else {}) do
		if not tree:IsA("BasePart") then
			continue
		end
		local room = math.max(tree.Size.X, tree.Size.Z) * 0.75 + 3
		local gone = false
		for i = 0, 10 do
			local p = between(a, b, i / 10)
			for k = 0, 9 do -- along the line of sight, up to what it looks at
				local gap = (p.At:Lerp(p.Look, k / 10) - tree.Position) * Vector3.new(1, 0, 1)
				gone = gone or gap.Magnitude < room
			end
		end
		if gone then
			tree:Destroy()
		end
	end
end

-- Runs step(seconds into it) every frame for this long.
local function run(seconds: number, step: (number) -> ())
	local t = 0
	while t < seconds do
		t += RunService.RenderStepped:Wait()
		step(math.min(t, seconds))
	end
end

-- While another window is in front, Studio only draws a quarter of its frames (15 a second
-- instead of 60) and mutes the game: that spoiled the first full recording. Waits behind the
-- pink until it's running smoothly again, saying what to do.
local SMOOTH = 30
local function framesPerSecond(seconds: number): number
	local started, frames = os.clock(), 0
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
		slate.Text = ("Click this window: only %d frames a second"):format(fps)
		fps = framesPerSecond(1)
	end
	slate.Text = name
end

-- Plays one shot. settle: seconds to sit on the first picture behind the pink, so it's loaded.
local function shot(name: string, settle: number, first: Pose, play: () -> ())
	slate.Text = name
	slate.Visible = true
	pose = first
	task.wait(math.max(SLATE, settle) - 0.5)
	waitUntilSmooth()
	task.wait(0.2)
	slate.Visible = false
	local started = os.clock()
	local playing, touching, checks, frames = true, 0, 0, 0
	task.spawn(function()
		while playing do
			RunService.RenderStepped:Wait()
			frames += 1
		end
	end)
	task.spawn(function()
		while playing do
			touching += overlaps()
			checks += 1
			task.wait(0.25)
		end
	end)
	local ok, err = pcall(play)
	playing = false
	if not ok then
		warn(("[Film] %s: %s"):format(name, tostring(err)))
	end
	local took = os.clock() - started
	local fps = frames / took
	print(("[Film] %s: %.2f s, visitors overlapping %.1f (0 is best), %d frames a second"):format(name, took, touching / math.max(1, checks), fps))
	if fps < SMOOTH then
		warn(("[Film] %s is choppy: film it again"):format(name))
	end
	slate.Visible = true
end

local function glide(name: string, seconds: number, a: Pose, b: Pose, settle: number?)
	clearTrees(a, b)
	shot(name, settle or 1.5, a, function()
		run(seconds, function(t)
			pose = between(a, b, t / seconds)
		end)
	end)
end

-- For trying out the recorder before a full run (StoreVideo = "Check"): moving game picture, a
-- pink band with a crate card and the real frame rate, and a sound twice a second. It never
-- ends. check_clip.py, next to the recording steps, tells whether all of it got into the file.
local function check()
	local a: Pose = { At = v(-34, 38, 34), Look = v(4, 3, -40), Fov = 42 }
	local b: Pose = { At = v(-19, 25, 14), Look = v(7, 3, -46), Fov = 42 }
	slate.AnchorPoint = Vector2.new(0, 1)
	slate.Position = UDim2.fromScale(0, 1)
	slate.Size = UDim2.fromScale(1, 0.25)
	slate.Text = "Recorder check"
	local UI = script.Parent.Parent:WaitForChild("UI")
	local Crate = require(UI:WaitForChild("Crate")) :: any
	local Sounds = require(UI:WaitForChild("Sounds")) :: any
	local card = Instance.new("Frame")
	card.BackgroundTransparency = 1
	card.Size = UDim2.fromScale(1, 1)
	card.SizeConstraint = Enum.SizeConstraint.RelativeYY
	card.Parent = slate
	Crate.View(card)
	task.spawn(function()
		while true do
			slate.Text = ("Recorder check: Studio draws %d frames a second"):format(framesPerSecond(1))
		end
	end)
	task.spawn(function()
		while true do
			Sounds.Build("PlaceDecor")
			task.wait(0.5)
		end
	end)
	while true do
		run(5, function(t)
			pose = between(a, b, t / 5)
		end)
		run(5, function(t)
			pose = between(b, a, t / 5)
		end)
	end
end

-- Animal close-ups ------------------------------------------------------------

local function findAnimal(id: string): BasePart?
	local root = Workspace:FindFirstChild("ZooAnimals")
	if root then
		for _, pen in root:GetChildren() do
			local part = pen:FindFirstChild(id)
			if part and part:IsA("BasePart") then
				return part
			end
		end
	end
	return nil
end

-- What could stand between the camera and an animal. Decor can't be found with raycasts, so
-- this checks the parts' boxes.
local function nearby(at: Vector3, but: BasePart): { BasePart }
	local list = {}
	for _, d in Workspace:GetDescendants() do
		if d:IsA("BasePart") and d ~= but and d.Transparency < 0.9 and (d.Position - at).Magnitude < 40 then
			if d.Size.X < 60 and d.Size.Z < 60 then -- not the ground or the sea
				table.insert(list, d)
			end
		end
	end
	return list
end

local function blocked(part: BasePart, from: Vector3, to: Vector3): boolean
	local a = part.CFrame:PointToObjectSpace(from)
	local d = part.CFrame:PointToObjectSpace(to) - a
	local half = part.Size / 2
	local near, far = 0, 1
	for _, axis in { { a.X, d.X, half.X }, { a.Y, d.Y, half.Y }, { a.Z, d.Z, half.Z } } do
		local p, q, h = axis[1], axis[2], axis[3]
		if math.abs(q) < 1e-6 then
			if math.abs(p) > h then
				return false
			end
		else
			local t1, t2 = (-h - p) / q, (h - p) / q
			near = math.max(near, math.min(t1, t2))
			far = math.min(far, math.max(t1, t2))
			if near > far then
				return false
			end
		end
	end
	return true
end

-- The clearest spot to film an animal from, in front of it. low and high: how far above its
-- middle to look from; over the visitors' heads, so nobody walks in front of the camera.
local function bestView(animal: BasePart, low: number, high: number): Vector3
	local size = math.max(animal.Size.X, animal.Size.Y, animal.Size.Z)
	local at = animal.Position
	local front = animal.CFrame.LookVector
	local heading = math.atan2(front.X, front.Z)
	local parts = nearby(at, animal)
	local across = Vector3.new(front.Z, 0, -front.X) * size * 0.4
	local targets = { at, at + across, at - across, at + Vector3.new(0, size * 0.4, 0) }
	local best, bestScore = at + front * 14 + Vector3.new(0, 5, 0), -math.huge
	for turn = -60, 60, 15 do
		for _, reach in { 10, 13, 16, 19 } do
			for _, height in { low, (low + high) / 2, high } do
				local yaw = heading + math.rad(turn)
				local from = at + Vector3.new(math.sin(yaw), 0, math.cos(yaw)) * (reach + size / 2) + Vector3.new(0, height, 0)
				local hits = 0
				for _, part in parts do
					for _, to in targets do
						if blocked(part, from, to) then
							hits += 1
						end
					end
				end
				-- A three-quarter view beats head-on, and closer beats further.
				local score = -hits * 2 - math.abs(math.abs(turn) - 25) / 40 - math.abs(reach - 13) / 8
				if score > bestScore then
					best, bestScore = from, score
				end
			end
		end
	end
	return best
end

-- Follows a live animal while the camera drifts slowly round it.
local function follow(name: string, id: string, seconds: number, fov: number, low: number, high: number)
	local animal = findAnimal(id)
	if not animal then
		warn("[Film] No " .. id .. " to film")
		return
	end
	-- Behind the pink: wait for it to set off walking, so it doesn't just stand there.
	slate.Text = name
	slate.Visible = true
	for _ = 1, 40 do
		local was = animal.Position
		task.wait(0.3)
		if (animal.Position - was).Magnitude > 0.3 then
			break
		end
	end
	local first: Pose = { At = bestView(animal, low, high), Look = animal.Position, Fov = fov }
	shot(name, 0.6, first, function()
		local from = if (animal.Position - first.Look).Magnitude > 2 then bestView(animal, low, high) else first.At
		local look = animal.Position
		local start = look
		local side = (look - from).Unit:Cross(Vector3.yAxis)
		run(seconds, function(t)
			look = look:Lerp(animal.Position, 0.06)
			local along = (look - start) * Vector3.new(0.8, 0, 0.8) -- keep pace, so it never fills the picture
			pose = { At = from + along + side * (t / seconds - 0.5) * 2, Look = look, Fov = fov }
		end)
	end)
end

-- The shots -------------------------------------------------------------------

local function opening()
	glide("1 opening", 6, { At = v(-34, 38, 34), Look = v(4, 3, -40), Fov = 42 }, { At = v(-19, 25, 14), Look = v(7, 3, -46), Fov = 42 })
end

-- Lays a path, places the Bamboo Grove and dresses it, through the same requests the build
-- menu sends. Returns the enclosure's plot number.
local function building(plan: any): number?
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local build = remotes:WaitForChild("ZooBuild") :: RemoteFunction
	local upgrades = remotes:WaitForChild("Upgrades") :: RemoteFunction
	local a: Pose = { At = v(38, 30, -50), Look = v(60, 4, -13), Fov = 40 }
	local b: Pose = { At = v(43, 23, -41), Look = v(60, 5, -13), Fov = 40 }
	local plot: number? = nil
	shot("2 building", 2, a, function()
		task.spawn(function()
			task.wait(0.5)
			for _, cell in plan.Lane do
				local ok, why = build:InvokeServer("Paths", { cell }, "Stone", 0)
				if not ok then
					warn("[Film] Path: " .. tostring(why))
				end
				task.wait(0.08)
			end
			task.wait(0.2)
			local ok, why, n = build:InvokeServer("Enclosure", plan.Pen, plan.At.X, plan.At.Z, plan.At.T)
			if not ok then
				warn("[Film] Enclosure: " .. tostring(why))
				return
			end
			plot = n
			task.wait(0.9)
			for _, item in plan.Dress do
				local placed, reason = upgrades:InvokeServer("Place", n, item.P, item.X, item.Z, item.T)
				if not placed then
					warn(("[Film] %s: %s"):format(item.P, tostring(reason)))
				end
				task.wait(0.1)
			end
		end)
		run(8, function(t)
			pose = between(a, b, t / 8)
		end)
	end)
	return plot
end

local function crate(plot: number, penId: string)
	local UI = script.Parent.Parent:WaitForChild("UI")
	local GachaMenu = require(UI:WaitForChild("GachaMenu")) :: any
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local a: Pose = { At = v(47, 17, -31), Look = v(62, 6, -13), Fov = 40 }
	shot("3 crate", 1.5, a, function()
		GachaMenu.Open(plot, penId)
		local popup = gui:WaitForChild("GachaMenu", 5)
		assert(popup, "the crate menu didn't open")
		task.wait(1.2)
		popup:SetAttribute("FilmSpin", true)
		local waited = 0
		while popup.Parent and waited < 40 do
			waited += task.wait()
		end
		run(3, function(t) -- the panda bounces in
			pose = between(a, { At = v(50, 14, -27), Look = v(62, 6, -13), Fov = 40 }, t / 3)
		end)
	end)
end

local function travel()
	local UI = script.Parent.Parent:WaitForChild("UI")
	local TravelMenu = require(UI:WaitForChild("TravelMenu")) :: any
	local a: Pose = { At = v(4, 17, 76), Look = v(31, 9, 49), Fov = 40 }
	local b: Pose = { At = v(12, 14, 70), Look = v(31, 9, 49), Fov = 40 }
	clearTrees(a, b)
	shot("8 airplane", 2, a, function()
		task.delay(2, function()
			TravelMenu.Open()
		end)
		run(5, function(t)
			pose = between(a, b, t / 5)
		end)
		local menu = Players.LocalPlayer:WaitForChild("PlayerGui"):FindFirstChild("TravelMenu")
		if menu then
			menu:Destroy()
		end
	end)
end

local function zoo()
	local test = StoreVideo.Mode() == "Test"
	local text = Workspace:GetAttribute("FilmPlan")
	while type(text) ~= "string" do
		task.wait(0.5)
		text = Workspace:GetAttribute("FilmPlan")
	end
	local plan = HttpService:JSONDecode(text :: string)
	for left = if test then TEST_WARM_UP else WARM_UP, 1, -1 do
		slate.Text = ("Filling the zoo with visitors: %d"):format(left)
		task.wait(1)
	end

	opening()
	local plot = building(plan)
	if plot then
		crate(plot, plan.Pen)
		for take = 1, if test then 1 else 4 do
			follow("5 panda " .. take, StoreVideo.Star, 4, 38, 7, 11)
		end
	end
	if not test then
		for left = BREAK, 1, -1 do
			slate.Text = ("Halfway: start a new recording. %d"):format(left)
			task.wait(1)
		end
	end
	local takes = if test then 1 else 3
	for take = 1, takes do
		glide("6 visitors A" .. take, 6, { At = v(32, 32, 10), Look = v(2, 3, -45), Fov = 42 }, { At = v(20, 19, -8), Look = v(-2, 4, -42), Fov = 42 })
		glide("6 visitors B" .. take, 6, { At = v(0, 23, -48), Look = v(0, 4, -6), Fov = 42 }, { At = v(0, 18, -38), Look = v(0, 4, 0), Fov = 42 })
	end
	for take = 1, takes do
		follow("7 T-rex " .. take, "TRex", 4, 40, 7, 12)
		follow("7 unicorn " .. take, "Unicorn", 4, 40, 2, 6)
	end
	glide("7 reef A", 5, { At = v(50, 25, -31), Look = v(61, 5, -48), Fov = 40 }, { At = v(56, 21, -33), Look = v(62, 5, -49), Fov = 40 })
	travel()
	glide("9 ending", 7, { At = v(-5, 23, 6), Look = v(6, 4, -46), Fov = 42 }, { At = v(-46, 50, 50), Look = v(2, 6, -40), Fov = 44 })
end

local function island()
	seat = CFrame.new(0, -20, 0)
	for left = 25, 1, -1 do
		slate.Text = ("Loading the island: %d"):format(left)
		task.wait(1)
	end
	-- The billboards stand in a ring 62 studs out, one every 36 degrees, facing the middle.
	local function ring(degrees: number, r: number, y: number): Vector3
		local a = math.rad(degrees)
		return v(math.cos(a) * r, y, math.sin(a) * r)
	end
	glide("8 island wide", 5, { At = v(30, 44, 62), Look = v(0, 6, -16), Fov = 46 }, { At = v(16, 33, 48), Look = v(0, 7, -22), Fov = 46 }, 6)
	for i, from in { 200, 20, 110 } do
		local name = "8 billboards " .. i
		local a: Pose = { At = ring(from, 26, 14), Look = ring(from, 62, 12), Fov = 46 }
		shot(name, 6, a, function()
			run(5, function(t)
				local k = ease(t / 5)
				pose = { At = ring(from + 30 * k, 26, 14), Look = ring(from + 34 * k, 62, 12), Fov = 46 }
			end)
		end)
	end
	glide("8 billboard close", 4, { At = ring(216, 34, 13), Look = ring(216, 62, 13), Fov = 40 }, { At = ring(216, 42, 13), Look = ring(216, 62, 13), Fov = 40 }, 6)
end

-- Normal play (StoreVideo = "Play"): the game as every player has it, with their character, the
-- usual camera and every button. Whoever is recording plays it with the mouse and keyboard. The
-- number keys walk the character along the paths, as steadily as a thumbstick would, with the
-- camera turning to follow; 0 or any walking key takes over again.
local WALK_ZOOM = 24
local WALK_PITCH = math.rad(-20)
local WALKING_KEYS = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Zero }
-- Through the left turnstile, beside the ticket office, as visitors do.
local ENTRANCE = { v(-3, 0, 40), v(-7.5, 0, 31), v(-7.5, 0, 14), v(-4, 0, 4), v(0, 0, -4) }
local function walks(): { [Enum.KeyCode]: { Vector3 } }
	-- The newest Bamboo Grove's sign, once it's built.
	local sign: Vector3? = nil
	local plots = Workspace:FindFirstChild("ZooPlots")
	for _, model in (if plots then plots:GetChildren() else {}) do
		local board = if model:GetAttribute("Pen") == "BambooForest_Enclosure" then model:FindFirstChild("PlotSign") else nil
		if board and board:IsA("Model") then
			sign = board:GetPivot().Position
		elseif board and board:IsA("BasePart") then
			sign = board.Position
		end
	end
	local back = {}
	for i = #ENTRANCE, 1, -1 do
		table.insert(back, ENTRANCE[i])
	end
	table.insert(back, v(20, 0, 42))
	table.insert(back, v(25, 0, 47)) -- beside the airplane
	return {
		[Enum.KeyCode.One] = { ENTRANCE[1], ENTRANCE[2], ENTRANCE[3], ENTRANCE[4], ENTRANCE[5], v(0, 0, -24) },
		[Enum.KeyCode.Two] = { v(4, 0, -30), v(48, 0, -30) }, -- along the avenue to the empty lawn
		[Enum.KeyCode.Three] = if sign then { v(sign.X, 0, -30), v(sign.X, 0, sign.Z - 4) } else {},
		[Enum.KeyCode.Four] = { v(80, 0, -30), v(62.5, 0, -31), v(4, 0, -30) }, -- past the reef and back
		[Enum.KeyCode.Five] = { v(0, 0, -34), v(0, 0, -96) }, -- up the main path
		[Enum.KeyCode.Six] = { v(0, 0, -24), table.unpack(back) }, -- out to the car park
	}
end

local function play()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	-- The Dev button is only there in Studio. The player list and chat show real names.
	local function hideDev(child: Instance)
		if child.Name == "DevPanel" and child:IsA("ScreenGui") then
			child.Enabled = false
		end
	end
	playerGui.ChildAdded:Connect(hideDev)
	for _, child in playerGui:GetChildren() do
		hideDev(child)
	end
	for _, item in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat } do
		task.spawn(function()
			for _ = 1, 20 do
				if pcall(function()
					StarterGui:SetCoreGuiEnabled(item, false)
				end) then
					return
				end
				task.wait(0.5)
			end
		end)
	end

	local route: { Vector3 }? = nil
	local step = 1
	UserInputService.InputBegan:Connect(function(input)
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if table.find(WALKING_KEYS, input.KeyCode) then
			route = nil
			return
		end
		local picked = walks()[input.KeyCode]
		if picked and #picked > 0 then
			route, step = picked, 1
			-- Zoomed to a steady distance, then the player can zoom again.
			local near, far = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
			player.CameraMaxZoomDistance = WALK_ZOOM
			player.CameraMinZoomDistance = WALK_ZOOM
			task.delay(0.2, function()
				player.CameraMinZoomDistance, player.CameraMaxZoomDistance = near, far
			end)
		end
	end)
	local yaw: number? = nil
	local stuck = 0
	-- After the usual controls, before the usual camera, which keeps whatever way it's turned.
	RunService:BindToRenderStep("FilmPlay", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = Workspace.CurrentCamera
		local path = route
		if not path or not camera or not root or not root:IsA("BasePart") or Workspace:GetAttribute("RevealStage") then
			yaw = nil
			return
		end
		local gap = (path[step] - root.Position) * Vector3.new(1, 0, 1)
		if gap.Magnitude < 1.5 then
			step += 1
			if step > #path then
				route = nil
			end
			return
		end
		player:Move(gap.Unit, false)
		-- Hop over whatever it's caught on.
		local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		stuck = if speed < 2 then stuck + dt else 0
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if stuck > 0.6 and humanoid then
			stuck = 0
			humanoid.Jump = true
		end
		local look = camera.CFrame.LookVector
		local now = yaw or math.atan2(-look.X, -look.Z)
		local wanted = math.atan2(-gap.X, -gap.Z)
		local turn = (wanted - now + math.pi) % (2 * math.pi) - math.pi
		now += turn * (1 - math.exp(-1.8 * dt))
		yaw = now
		camera.CFrame = CFrame.new(camera.CFrame.Position) * CFrame.Angles(0, now, 0) * CFrame.Angles(WALK_PITCH, 0, 0)
	end)
	print("[Film] Play: keys 1 to 6 walk (1 into the zoo, 2 to the empty lawn, 3 to the new enclosure's sign, 4 past the reef, 5 up the main path, 6 to the airplane), 0 stops.")
	while true do
		local fps = framesPerSecond(5)
		local visitors = Workspace:FindFirstChild("Visitors")
		print(("[Film] Play: %d frames a second, %d visitors"):format(fps, if visitors then #visitors:GetChildren() else 0))
		if fps < SMOOTH then
			warn("[Film] Play is choppy: click the game view so Studio is in front")
		end
	end
end

function Film.Start(hub: boolean)
	if not StoreVideo.On() then
		return
	end
	if StoreVideo.Mode() == "Play" then
		task.spawn(play)
		return
	end
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "FilmSlate"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	slate = Instance.new("TextLabel")
	slate.Size = UDim2.fromScale(1, 1)
	slate.BackgroundColor3 = PINK
	slate.BorderSizePixel = 0
	slate.Font = Enum.Font.FredokaOne
	slate.TextSize = 48
	slate.TextColor3 = Color3.new(1, 1, 1)
	slate.Text = "Getting ready"
	slate.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	task.spawn(function()
		while not player.Character do
			task.wait(0.2)
		end
		task.wait(3) -- every screen has been made by now
		local HideUi = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("HideUi")) :: any
		HideUi.Hide(true)
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", false)
		end)

		-- After everything else has moved the camera; a crate opening keeps its own.
		RunService:BindToRenderStep("Film", Enum.RenderPriority.Last.Value, function()
			local camera = Workspace.CurrentCamera
			if not camera or Workspace:GetAttribute("RevealStage") then
				return
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.FieldOfView = pose.Fov
			camera.CFrame = CFrame.lookAt(pose.At, pose.Look)
			camera.Focus = CFrame.new(pose.Look)
		end)
		-- The player's character waits out of sight, in the middle so the whole zoo stays loaded.
		task.spawn(function()
			while true do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if character and root and root:IsA("BasePart") then
					root.Anchored = true
					character:PivotTo(seat)
				end
				task.wait(1)
			end
		end)

		if StoreVideo.Mode() == "Check" then
			check() -- until Stop is pressed
		elseif hub then
			island()
		else
			zoo()
		end
		slate.Text = "Done"
		slate.Visible = true
		print("[Film] Done")
	end)
end

return Film
