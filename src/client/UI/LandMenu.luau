--!strict
-- "Buy this land?" pop-up, opened from a field's For Sale sign.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared:WaitForChild("Economy"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local buyLand = remotes:WaitForChild("BuyLand") :: RemoteFunction

local LandMenu = {}

function LandMenu.Open(id: string, name: string, price: number, _plots: number)
	local player = Players.LocalPlayer
	local popup = Popup.Open("LandMenu", 520, 300, { Title = "Land for sale", TitleColor = Theme.Leaf })
	local panel = popup.Panel
	local title = Theme.Label(panel, name, UDim2.new(1, -60, 0, 44), UDim2.fromOffset(30, 34))
	Theme.MaxText(title, 34)
	local about = Theme.Body(panel, "Open grass for you to build on: lay paths, place enclosures, buildings and decor wherever you like.", 18, UDim2.new(1, -60, 0, 50), UDim2.fromOffset(30, 84))
	about.TextWrapped = true
	local cost = Theme.Chip(panel, ("%s coins"):format(Economy.Format(price)), Theme.Coin, 22)
	cost.AnchorPoint = Vector2.new(0.5, 0)
	cost.Position = UDim2.new(0.5, 0, 0, 146)

	local buy = Theme.Button(panel, "Buy it!", Theme.ButtonGreen, UDim2.fromOffset(220, 64), UDim2.new(0, 30, 1, -86))
	local later = Theme.Button(panel, "Not now", Theme.ButtonCream, UDim2.fromOffset(200, 64), UDim2.new(1, -230, 1, -86))
	later.Activated:Connect(function()
		popup:Close()
	end)
	local busy = false
	buy.Activated:Connect(function()
		if busy then
			return
		end
		local coins = player:GetAttribute("Coins")
		if type(coins) == "number" and coins < price then
			Popup.Toast(("You need %s coins for this land. Keep those visitors coming!"):format(Economy.Format(price)))
			return
		end
		busy = true
		local ok, err = buyLand:InvokeServer(id)
		busy = false
		if ok then
			popup:Close()
			Popup.Toast(("%s is yours! Build some enclosures there."):format(name))
		else
			Popup.Toast(err or "Couldn't buy that land.")
		end
	end)
end

return LandMenu
