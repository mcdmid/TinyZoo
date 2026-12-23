--!strict
-- The gacha's exact odds, one tap from the gacha box (Cam, 23 Dec: every roll is a crate now).
-- Roblox's paid random items rules: every possible outcome is listed with its chance as a
-- number before you spend, and the numbers move with luck levels and lucky boosts. The button
-- that opens this has to say what it is in words (an "i" on its own isn't enough).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AnimalCatalog = require(Shared:WaitForChild("AnimalCatalog"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Luck = require(Shared:WaitForChild("Luck"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local LuckMenu = require(script.Parent:WaitForChild("LuckMenu"))

local OddsMenu = {}

local WIDTH, HEIGHT = 600, 400
local COLUMN, ROW = 266, 44

-- "16.6667%", "7%": four decimal places at most (Roblox's rounding rule), no trailing zeros.
function OddsMenu.Percent(value: number): string
	local text = ("%.4f"):format(value)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

-- Each animal's chance (out of 100) at a luck level, commonest first. The same sum the server
-- does: pick a rarity this zone has, by weight, then any animal of that rarity.
function OddsMenu.Chances(zone: string, level: number): { { Animal: AnimalCatalog.Animal, Chance: number } }
	local byRarity: { [string]: { AnimalCatalog.Animal } } = {}
	for _, animal in AnimalCatalog do
		if animal.Zone == zone then
			local group = byRarity[animal.Rarity] or {}
			byRarity[animal.Rarity] = group
			table.insert(group, animal)
		end
	end
	local weights = Luck.Weights(level)
	local total = 0
	for rarity in byRarity do
		total += weights[rarity] or 0
	end
	local list = {}
	for _, rarity in Config.Rarities do
		local group = byRarity[rarity] or {}
		for _, animal in group do
			table.insert(list, { Animal = animal, Chance = (weights[rarity] or 0) / total / #group * 100 })
		end
	end
	return list
end

function OddsMenu.Open(plot: number, penId: string)
	local pen = PenCatalog.ById[penId]
	if not pen then
		return
	end
	local popup = Popup.Open("OddsMenu", WIDTH, HEIGHT, { Title = pen.ZoneName .. " odds", TitleColor = Theme.Sky })
	popup.Gui.DisplayOrder = 12 -- above the gacha box it was opened from
	local panel = popup.Panel
	local about = Theme.Body(panel, "", 17, UDim2.new(1, -110, 0, 24), UDim2.fromOffset(30, 32))
	about.TextXAlignment = Enum.TextXAlignment.Left

	local chances: { TextLabel } = {}
	local perColumn = math.ceil(#OddsMenu.Chances(pen.Zone, 0) / 2)
	for i, entry in OddsMenu.Chances(pen.Zone, 0) do
		local column, row = (i - 1) // perColumn, (i - 1) % perColumn
		local pill = Instance.new("Frame")
		pill.Name = entry.Animal.Id
		pill.Position = UDim2.fromOffset(28 + column * (COLUMN + 12), 68 + row * (ROW + 6))
		pill.Size = UDim2.fromOffset(COLUMN, ROW)
		pill.BackgroundColor3 = Theme.Rarity[entry.Animal.Rarity]
		pill.Parent = panel
		Theme.Round(pill, 14)
		local name = Theme.Body(pill, entry.Animal.Name, 16, UDim2.new(1, -98, 0, 22), UDim2.fromOffset(12, 3))
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextColor3 = Theme.Text
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local rarity = Theme.Body(pill, entry.Animal.Rarity, 13, UDim2.new(1, -98, 0, 16), UDim2.fromOffset(12, 24))
		rarity.TextXAlignment = Enum.TextXAlignment.Left
		rarity.TextColor3 = Theme.Text
		local chance = Theme.Body(pill, "", 17, UDim2.fromOffset(86, ROW), UDim2.new(1, -98, 0, 0))
		chance.TextXAlignment = Enum.TextXAlignment.Right
		chance.TextColor3 = Theme.Text
		chances[i] = chance
	end
	Theme.Body(panel, "Every spin gives you one animal. Chances are rounded, so the total shown may not equal exactly 100%.", 14,
		UDim2.new(1, -60, 0, 40), UDim2.new(0, 30, 1, -56))

	local shown: number? = nil
	local function refresh()
		local bonus = LuckMenu.Bonus(plot)
		local level = LuckMenu.Level(pen.Zone) + bonus
		if level == shown then
			return
		end
		shown = level
		about.Text = if bonus > 0
			then ("Your chances right now, with luck level %d and your gift's lucky boost (+%d)"):format(level - bonus, bonus)
			else ("Your chances right now, at luck level %d"):format(level)
		for i, entry in OddsMenu.Chances(pen.Zone, level) do
			chances[i].Text = OddsMenu.Percent(entry.Chance)
		end
	end
	refresh()
	-- A lucky boost can run out while this is open.
	task.spawn(function()
		while popup.Gui:IsDescendantOf(game) do
			refresh()
			task.wait(0.5)
		end
	end)
end

return OddsMenu
