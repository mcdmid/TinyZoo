--!strict
-- Opens the right menu when the player uses a plot's prompt: the build menu on an empty
-- plot, then (once the enclosure has popped in) the animal gacha; F on a built enclosure
-- opens the Enclosure upgrades menu.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildMenu = require(script.Parent:WaitForChild("BuildMenu"))
local GachaMenu = require(script.Parent:WaitForChild("GachaMenu"))
local UpgradesMenu = require(script.Parent:WaitForChild("UpgradesMenu"))
local Popup = require(script.Parent:WaitForChild("Popup"))
local LandMenu = require(script.Parent:WaitForChild("LandMenu"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")

local PlotMenus = {}


function PlotMenus.Start()
	local open = false
	local function guard(fn: () -> ())
		if open then
			return
		end
		open = true
		fn()
		-- Menus disable the prompts while they're up, so a short lock is enough here.
		task.delay(0.5, function()
			open = false
		end)
	end

	(remotes:WaitForChild("PlotPrompt") :: RemoteEvent).OnClientEvent:Connect(function(plot: number, mode: string, penId: string?)
		guard(function()
			if mode == "Build" then
				-- The gacha opens from the enclosure's "Add an animal" prompt, not straight away.
				BuildMenu.Open(plot, function(_builtPen: string) end)
			elseif mode == "Gacha" then
				GachaMenu.Open(plot, penId)
			elseif mode == "Upgrades" then
				UpgradesMenu.Open(plot, penId)
			end
		end)
	end);

	(remotes:WaitForChild("LandPrompt") :: RemoteEvent).OnClientEvent:Connect(function(id: string, name: string, price: number, plots: number)
		guard(function()
			LandMenu.Open(id, name, price, plots)
		end)
	end);

	(remotes:WaitForChild("Notice") :: RemoteEvent).OnClientEvent:Connect(function(text: string)
		Popup.Toast(text)
	end)
end

return PlotMenus
