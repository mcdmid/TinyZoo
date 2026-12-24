--!strict
-- Who a VIP visit could bring, and how likely each one is, shown before anyone pays (Cam, 24 Dec).
-- Roblox's paid random items rules want every possible outcome with its chance as a percentage.
-- The pick itself is VisitorService's: one of the VIPs whose model is in the game, all equal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local VipCatalog = require(Shared:WaitForChild("VipCatalog"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local ModelView = require(script.Parent:WaitForChild("ModelView"))
local OddsMenu = require(script.Parent:WaitForChild("OddsMenu"))

local VipOdds = {}

export type Options = {
	OnBuy: (() -> ())?, -- the buy button (nil: not for sale in this region)
	OnBack: () -> (), -- back to the shop
}

local WIDTH, HEIGHT = 720, 404
local COLUMNS = 5
local CARD_W, CARD_H, GAP = 126, 120, 8
local PICTURE_H = 70

local function possible(): { VipCatalog.Vip }
	local list = {}
	for _, vip in VipCatalog do
		if ModelView.Template(vip.Id) then
			table.insert(list, vip)
		end
	end
	return if #list > 0 then list else VipCatalog
end

-- "1 of 10 VIPs, 10% chance each"
function VipOdds.Summary(): string
	local count = #possible()
	return ("1 of %d VIPs, %s chance each"):format(count, OddsMenu.Percent(100 / count))
end

function VipOdds.Open(options: Options)
	local popup = Popup.Open("VipOdds", WIDTH, HEIGHT, { Title = "VIP odds", TitleColor = Theme.Sun })
	local panel = popup.Panel
	local about = Theme.Body(panel, "You get one of these, picked at random. If a VIP is already here, they stay longer instead.", 15,
		UDim2.new(1, -90, 0, 24), UDim2.fromOffset(28, 32))
	about.TextXAlignment = Enum.TextXAlignment.Left

	local list = possible()
	local chance = OddsMenu.Percent(100 / #list)
	for i, vip in list do
		local column, row = (i - 1) % COLUMNS, (i - 1) // COLUMNS
		local card = Theme.CardFrame(panel)
		card.Name = vip.Id
		card.Position = UDim2.fromOffset(29 + column * (CARD_W + GAP), 62 + row * (CARD_H + GAP))
		card.Size = UDim2.fromOffset(CARD_W, CARD_H)
		local well = Theme.PreviewWell(card, UDim2.new(1, -10, 0, PICTURE_H), UDim2.fromOffset(5, 5))
		-- The swap cards' warm backdrop: on pale blue the Astronaut's white suit vanished (Studio, 24 Dec).
		well.BackgroundColor3 = ModelView.AnimalCard
		ModelView.Shade(well, vip.Id, CARD_W - 10, 118, 12)
		ModelView.Animal(well, vip.Id)
		local name = Theme.Body(card, vip.Name, 14, UDim2.new(1, -8, 0, 18), UDim2.fromOffset(4, PICTURE_H + 7))
		name.TextColor3 = Theme.Text
		name.TextScaled = true -- "Wildlife TV presenter" shrinks a little to stay on one line
		name.TextWrapped = false
		Theme.MaxText(name, 14)
		local odds = Theme.Label(card, chance, UDim2.new(1, -8, 0, 20), UDim2.fromOffset(4, PICTURE_H + 25))
		Theme.MaxText(odds, 18)
	end

	local back = Theme.Button(panel, "‹  Back", Theme.ButtonCream, UDim2.fromOffset(180, 60), UDim2.new(0, 30, 1, -78))
	back.Activated:Connect(function()
		popup:Close()
		options.OnBack()
	end)
	local onBuy = options.OnBuy
	if onBuy then
		local buy = Theme.Button(panel, ("Invite a VIP  ·  R$ %d"):format(Config.Vip.Price), Theme.Sun, UDim2.fromOffset(300, 60), UDim2.new(1, -330, 1, -78))
		buy.Activated:Connect(function()
			popup:Close()
			onBuy()
		end)
	else
		local note = Theme.Body(panel, "Not available in your region.", 17, UDim2.fromOffset(300, 60), UDim2.new(1, -330, 1, -78))
		note.TextXAlignment = Enum.TextXAlignment.Right
	end
end

return VipOdds
