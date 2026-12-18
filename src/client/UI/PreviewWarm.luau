--!strict
-- Keeps the decorate menu's pictures ready (Cam, 18 Dec: they took about 5 seconds to show).
-- Roblox only streams a mesh in once something on screen draws it, so as soon as an enclosure is
-- built, its zone's pieces are drawn once in a tiny, all but see-through corner of the screen and
-- kept there. The menu's own pictures then have their meshes in memory already.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DecorKit = require(Shared:WaitForChild("DecorKit"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))

local PreviewWarm = {}

local CHECK_SECONDS = 2
local PER_STEP = 2 -- pictures made per frame, so a new enclosure doesn't cause a hitch

local warmed: { [string]: boolean } = {}

local function warm(holder: ScreenGui, theme: string)
	local pieces = DecorKit.ForTheme(theme)
	if #pieces == 0 then
		return -- the pen kit hasn't arrived yet: try again at the next check
	end
	warmed[theme] = true
	for i, info in pieces do
		local model = DecorKit.Model(info.Name)
		if model then
			local frame = Instance.new("Frame")
			frame.Name = info.Name
			frame.BackgroundTransparency = 1
			frame.Size = UDim2.fromOffset(2, 2)
			frame.Parent = holder
			local view = ModelView.Piece(frame, model)
			view.ImageTransparency = 0.99
		end
		if i % PER_STEP == 0 then
			task.wait()
		end
	end
end

function PreviewWarm.Start()
	local holder = Instance.new("ScreenGui")
	holder.Name = "PreviewWarm"
	holder.ResetOnSpawn = false
	holder.IgnoreGuiInset = true
	holder.DisplayOrder = -100
	holder.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	task.spawn(function()
		while true do
			local root = Workspace:FindFirstChild("ZooPlots")
			for _, plot in if root then root:GetChildren() else {} do
				local id = plot:GetAttribute("Pen")
				local pen = if type(id) == "string" then PenCatalog.ById[id] else nil
				if pen and pen.Theme and not warmed[pen.Theme] then
					warm(holder, pen.Theme)
				end
			end
			task.wait(CHECK_SECONDS)
		end
	end)
end

return PreviewWarm
