--!strict
-- Combining two matching enclosures that stand side by side into one big one (Nikki and Cam,
-- 30 Dec). Find lists the pairs that can be combined near you; Open asks before paying, with both
-- enclosures lit up in the zoo. The server makes the real checks (PlotService.Combine).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local ZooAreas = require(Shared:WaitForChild("ZooAreas"))
local ZooLand = require(Shared:WaitForChild("ZooLand"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local Sounds = require(script.Parent:WaitForChild("Sounds"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local CombineMenu = {}

export type Pair = { Lead: number, Second: number, Pen: PenCatalog.Pen, Away: number }

local function plotModel(plot: number): Model?
	local root = Workspace:FindFirstChild("ZooPlots")
	local model = root and root:FindFirstChild("Plot" .. plot)
	return if model and model:IsA("Model") then model else nil
end

-- The placed enclosures of this kind that aren't combined yet (ZooLand.FitEnclosure), leaving out one.
function CombineMenu.Matching(land: ZooLand.State, penId: string, except: number?): { [number]: boolean }
	local same = {}
	local pen = PenCatalog.ById[penId]
	if pen and PenCatalog.CanCombine(pen) then
		for n, at in land.Plots do
			local model = if n ~= except and not at.L and not ZooLand.SecondOf(land, n) then plotModel(n) else nil
			if model and model:GetAttribute("Pen") == penId then
				same[n] = true
			end
		end
	end
	return same
end

-- Every pair that can be combined, nearest first. plot: only pairs with this enclosure in.
function CombineMenu.Find(plot: number?): { Pair }
	local root = Workspace:FindFirstChild("ZooPlots")
	if not root then
		return {}
	end
	local plots = ZooLand.DecodePlots(root:GetAttribute("Placed") :: string?)
	local state = {
		Plots = plots,
		Paths = (ZooLand.DecodePaths(root:GetAttribute("Paths") :: string?)),
		PathStyles = {},
		PathTurns = {},
		Owned = ZooAreas.Owned(Players.LocalPlayer:GetAttribute("Areas") :: string?),
		Amenities = {},
		Decor = {},
	} :: ZooLand.State
	local character = Players.LocalPlayer.Character
	local me = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local list: { Pair } = {}
	for a in plots do
		for b in plots do
			local modelA, modelB = plotModel(a), plotModel(b)
			local penId = modelA and modelA:GetAttribute("Pen")
			local pen = if type(penId) == "string" then PenCatalog.ById[penId] else nil
			if a < b and (plot == nil or plot == a or plot == b) and pen and modelB and modelB:GetAttribute("Pen") == penId
				and PenCatalog.CanCombine(pen) then
				local lead, second = a, b
				-- The one whose sign is on the better side keeps it: by a path, or at least not
				-- squeezed against the land's edge.
				local signA, signB = ZooLand.SignSide(state, plots[a]), ZooLand.SignSide(state, plots[b])
				if signB > signA or (plot == b and signA == signB) then
					lead, second = b, a
				end
				-- A sign facing the other enclosure can't stay: then the other one keeps its sign.
				if not ZooLand.CheckCombine(state, lead, second) then
					lead, second = second, lead
				end
				if ZooLand.CheckCombine(state, lead, second) then
					local middle = (ZooLand.PlotCentre(plots[a]) + ZooLand.PlotCentre(plots[b])) / 2
					table.insert(list, { Lead = lead, Second = second, Pen = pen, Away = if me then (me.Position - middle).Magnitude else 0 })
				end
			end
		end
	end
	table.sort(list, function(x: Pair, y: Pair)
		return x.Away < y.Away
	end)
	return list
end

-- Asks before combining. With several pairs, "Another pair" goes through them.
function CombineMenu.Open(pairsFound: { Pair })
	if #pairsFound == 0 then
		Popup.Toast("Place two of the same enclosure side by side on your land first.")
		return
	end
	local popup = Popup.Open("CombineMenu", 640, 330, { Title = "Combine enclosures?", TitleColor = Theme.Sun })
	local panel = popup.Panel
	local index = 1

	local well = Theme.PreviewWell(panel, UDim2.fromOffset(236, 184), UDim2.fromOffset(24, 40))
	local name = Theme.Label(panel, "", UDim2.fromOffset(340, 30), UDim2.fromOffset(278, 40))
	name.TextXAlignment = Enum.TextXAlignment.Left
	Theme.MaxText(name, 26)
	local text = Theme.Body(panel, ("The fence between them comes down, and up to %d animals share the whole place. Everyone and everything inside stays. It can't be split again."):format(
		Config.MaxAnimalsPerPen * 2), 17, UDim2.fromOffset(338, 100), UDim2.fromOffset(278, 74))
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	local another = Theme.Button(panel, "", Theme.ButtonCream, UDim2.fromOffset(230, 44), UDim2.fromOffset(278, 180))
	another.TextSize = 18
	another.Visible = #pairsFound > 1

	local no = Theme.Button(panel, "Not now", Theme.ButtonCream, UDim2.fromOffset(190, 64), UDim2.new(0, 24, 1, -84))
	local yes = Theme.Button(panel, "", Theme.ButtonGreen, UDim2.fromOffset(384, 64), UDim2.new(1, -408, 1, -84))

	-- Both enclosures light up, so you can see which two it is.
	local lights: { Highlight } = {}
	for i = 1, 2 do
		local light = Instance.new("Highlight")
		light.FillColor = Theme.Sun
		light.FillTransparency = 0.7
		light.OutlineColor = Theme.Sun
		light.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		light.Parent = Workspace.CurrentCamera
		lights[i] = light
	end
	popup.Gui.Destroying:Connect(function()
		for _, light in lights do
			light:Destroy()
		end
	end)

	local function show()
		local pair = pairsFound[index]
		local old = well:FindFirstChildOfClass("ViewportFrame")
		if old then
			old:Destroy()
		end
		ModelView.Pen(well, pair.Pen, true)
		name.Text = "Two of your " .. pair.Pen.Name
		another.Text = ("Another pair  (%d of %d)"):format(index, #pairsFound)
		Theme.CoinText(yes, ("Combine  ·  %s"):format(Economy.Format(PenCatalog.CombineCost(pair.Pen))))
		lights[1].Adornee = plotModel(pair.Lead)
		lights[2].Adornee = plotModel(pair.Second)
	end
	show()
	another.Activated:Connect(function()
		index = index % #pairsFound + 1
		show()
	end)
	no.Activated:Connect(function()
		popup:Close()
	end)
	local busy = false
	yes.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		local pair = pairsFound[index]
		local ok, err = remote:InvokeServer("Combine", pair.Lead, pair.Second)
		busy = false
		if ok then
			Sounds.Build("PlaceEnclosure")
			popup:Close()
		else
			Sounds.Build("CantPlace")
			Popup.Toast(if type(err) == "string" then err else "Couldn't combine them.")
		end
	end)
end

return CombineMenu
