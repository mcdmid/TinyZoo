--!strict
-- The zoo first, the view second (Cam, 22 Dec: "prioritise performance within the zoo, and only
-- worry about loading the islands in the sea etc if performance is going well").
--
-- The server leaves the far scenery in ReplicatedStorage.FarScenery instead of in the world:
-- the trees in the fields, the palms along the beach and the islands out at sea. Together
-- they're about 270,000 triangles, against 140,000 for the starter map. Each device brings them in one
-- group at a time, nearest first, while the game runs smoothly, and drops them again
-- (furthest first) if it stops. Phones and tablets start with none of it, computers with all.
--
-- Level 0 = struggling even without them: also no shadows, glow or sun rays.
-- Level 1 = the zoo as normal. Levels 2, 3, 4 = plus trees, palms, islands.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StoreVideo = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StoreVideo"))
local FrameRate = require(script.Parent:WaitForChild("FrameRate"))

local Detail = {}

local GROUPS = { "Trees", "Palms", "Islands" } -- in the order they come in
local FADE = 1.2 -- seconds for a group to fade in

local copies: { [string]: Folder } = {}

local function fadeIn(folder: Folder)
	local parts: { BasePart } = {}
	for _, inst in folder:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.LocalTransparencyModifier = 1
			table.insert(parts, inst)
		end
	end
	folder.Parent = Workspace
	task.spawn(function()
		local t = 0
		while t < FADE do
			t += RunService.RenderStepped:Wait()
			for _, part in parts do
				part.LocalTransparencyModifier = math.max(0, 1 - t / FADE)
			end
		end
	end)
end

local function showGroup(name: string, show: boolean, fade: boolean)
	local folder = copies[name]
	if not show then
		if folder then
			folder.Parent = nil
		end
		return
	end
	if folder and folder.Parent then
		return
	end
	if not folder then
		local far = ReplicatedStorage:FindFirstChild("FarScenery")
		local source = far and far:FindFirstChild(name)
		if not (source and source:IsA("Folder")) then
			return
		end
		folder = source:Clone()
		folder.Name = "Far" .. name
		copies[name] = folder
	end
	if fade then
		fadeIn(folder)
	else
		folder.Parent = Workspace
	end
end

-- Level 0 turns off the costly lighting, remembering how it was.
local before: { Shadows: boolean, Effects: { PostEffect } }? = nil
local function plainLight(on: boolean)
	if on and not before then
		local effects: { PostEffect } = {}
		for _, e in Lighting:GetChildren() do
			if (e:IsA("BloomEffect") or e:IsA("SunRaysEffect")) and e.Enabled then
				table.insert(effects, e)
				e.Enabled = false
			end
		end
		before = { Shadows = Lighting.GlobalShadows, Effects = effects }
		Lighting.GlobalShadows = false
	elseif not on and before then
		Lighting.GlobalShadows = before.Shadows
		for _, e in before.Effects do
			e.Enabled = true
		end
		before = nil
	end
end

local function apply(level: number, fade: boolean)
	plainLight(level == 0)
	for i, name in GROUPS do
		showGroup(name, level >= i + 1, fade)
	end
	Workspace:SetAttribute("DetailLevel", level) -- this device only; handy in Studio's Explorer
end

function Detail.Start(hub: boolean)
	local top = if hub then 1 else #GROUPS + 1 -- Zoo Island has no far scenery of this kind
	task.spawn(function()
		if not hub then
			local far = ReplicatedStorage:WaitForChild("FarScenery", 60)
			if far then
				for _, name in GROUPS do
					far:WaitForChild(name, 10)
				end
			end
		end
		-- Loading is always bumpy, so only start judging once the player is in.
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		if not Players.LocalPlayer.Character then
			Players.LocalPlayer.CharacterAdded:Wait()
		end
		local meter = FrameRate.New(if UserInputService.TouchEnabled then 1 else top, top)
		apply(meter.Level, false)
		if StoreVideo.On() then
			return -- recording slows the game down, but the scenery stays in the picture
		end
		RunService.RenderStepped:Connect(function(dt)
			if Workspace:GetAttribute("RevealStage") then
				return -- a crate is opening with the zoo out of sight: that says nothing about the zoo
			end
			if FrameRate.Feed(meter, dt) then
				apply(meter.Level, true)
			end
		end)
	end)
end

return Detail
