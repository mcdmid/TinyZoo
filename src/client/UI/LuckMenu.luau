--!strict
-- Gacha luck for one zone, opened from the Luck button in the gacha box (Cam, 16 Dec: it
-- lives with the gacha now, not behind a separate prompt). Shows the stars, the odds now and
-- after the next level, and a button to buy the next level (UpgradeService "BuyLuck").

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PenCatalog = require(Shared:WaitForChild("PenCatalog"))
local Luck = require(Shared:WaitForChild("Luck"))
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Upgrades") :: RemoteFunction

local LuckMenu = {}

local WIDTH, HEIGHT = 560, 420

function LuckMenu.Level(zone: string): number
	local v = Players.LocalPlayer:GetAttribute(Luck.Attribute(zone))
	return if type(v) == "number" then v else 0
end

-- Extra luck levels right now from the daily gift: a timed boost on every spin, or (older
-- saves) lucky spins left in this enclosure. The server adds the same (GachaService).
function LuckMenu.Bonus(plot: number): number
	local player = Players.LocalPlayer
	local rolls = player:GetAttribute("LuckyRolls")
	local boostUntil = player:GetAttribute("LuckBoostUntil")
	local lucky = (player:GetAttribute("LuckyPlot") == plot and type(rolls) == "number" and rolls > 0)
		or (type(boostUntil) == "number" and boostUntil > os.time())
	return if lucky then Config.DailyGift.LuckBonus else 0
end

function LuckMenu.Open(plot: number, penId: string)
	local player = Players.LocalPlayer
	local pen = PenCatalog.ById[penId]
	if not pen then
		return
	end
	local popup = Popup.Open("LuckMenu", WIDTH, HEIGHT, { Title = pen.ZoneName .. " luck", TitleColor = Theme.Sun })
	popup.Gui.DisplayOrder = 12 -- above the gacha box it was opened from
	local panel = popup.Panel

	local about = Theme.Body(panel, ("Better odds for every %s spin."):format(pen.ZoneName), 17, UDim2.new(1, -60, 0, 24), UDim2.fromOffset(30, 30))
	about.TextXAlignment = Enum.TextXAlignment.Left

	local stars, setStars = Theme.Stars(panel, 32, Luck.MaxLevel)
	stars.Position = UDim2.fromOffset(30, 60)
	local levelLabel = Theme.Label(panel, "", UDim2.fromOffset(240, 30), UDim2.new(1, -270, 0, 64))
	levelLabel.TextXAlignment = Enum.TextXAlignment.Right
	Theme.MaxText(levelLabel, 24)

	-- One pill per rarity: the odds now, and after the next level.
	local rows: { [string]: TextLabel } = {}
	for i, rarity in Config.Rarities do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.fromOffset(30, 106 + (i - 1) * 40)
		row.Size = UDim2.new(1, -60, 0, 34)
		row.BackgroundColor3 = Theme.Rarity[rarity]
		row.FontFace = Theme.BodyFace
		row.TextSize = 18
		row.TextColor3 = Theme.Text
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Parent = panel
		Theme.Round(row, 999)
		Theme.Pad(row, 0, 16, 0, 16)
		rows[rarity] = row
	end

	local buy = Theme.Button(panel, "", Theme.ButtonGreen, UDim2.fromOffset(340, 64), UDim2.new(0.5, -170, 1, -84))

	local function refresh()
		local level = LuckMenu.Level(pen.Zone)
		levelLabel.Text = ("Level %d of %d"):format(level, Luck.MaxLevel)
		setStars(level)
		local bonus = LuckMenu.Bonus(plot)
		about.Text = ("Better odds for every %s spin."):format(pen.ZoneName)
			.. (if bonus > 0 then (" Your gift's lucky boost (+%d) is counted."):format(bonus) else "")
		local now = Luck.Weights(level + bonus)
		local nextCost = Luck.NextCost(pen.Zone, level)
		local after = if nextCost then Luck.Weights(level + bonus + 1) else nil
		for _, rarity in Config.Rarities do
			local text = ("%s   %s%%"):format(rarity, tostring(now[rarity]))
			if after and after[rarity] ~= now[rarity] then
				text ..= ("   →   %s%%"):format(tostring(after[rarity]))
			end
			rows[rarity].Text = text
		end
		if nextCost then
			Theme.CoinText(buy, ("Luck up  ·  %s"):format(Economy.Format(nextCost)))
		else
			Theme.CoinText(buy, "Max luck!", true)
		end
		buy.BackgroundColor3 = if nextCost then Theme.ButtonGreen else Theme.ButtonCream
	end
	refresh()
	local conn = player:GetAttributeChangedSignal(Luck.Attribute(pen.Zone)):Connect(refresh)
	popup.Gui.Destroying:Connect(function()
		conn:Disconnect()
	end)

	local busy = false
	buy.Activated:Connect(function()
		if busy or not Luck.NextCost(pen.Zone, LuckMenu.Level(pen.Zone)) then
			return
		end
		busy = true
		local ok, result = remote:InvokeServer("BuyLuck", plot)
		busy = false
		if ok then
			refresh()
		else
			Popup.Toast(result or "Couldn't upgrade luck.")
		end
	end)
end

return LuckMenu
