--!strict
-- Visiting other zoos (Cam, 16 Dec). A round "Visit" bus button on the right edge opens:
--   * at home: your Zoo Code to share, your likes, and a box to type a friend's code;
--   * visiting: Give Boost Ticket, Like, Go home (and you can hop to another code).
-- A chip at the top shows whose zoo you're in and any running boost. Server: VisitService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local Popup = require(script.Parent:WaitForChild("Popup"))

local VisitMenu = {}

local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Visit") :: RemoteFunction
local busy = false

type Info = {
	Code: string,
	Host: string?,
	HostCode: string?,
	TicketUsed: boolean,
	Liked: boolean,
	Likes: number,
	Studio: boolean,
}

local function call(action: string, arg: any?): (boolean, any)
	if busy then
		return false, nil
	end
	busy = true
	local ok, a, b = pcall(function()
		return remote:InvokeServer(action, arg)
	end)
	busy = false
	if not ok then
		return false, "Couldn't reach the server."
	end
	return a, b
end

local function codeBox(parent: Instance, y: number, onGo: (string) -> ())
	local box = Instance.new("TextBox")
	box.Name = "CodeBox"
	box.Position = UDim2.fromOffset(40, y)
	box.Size = UDim2.new(1, -230, 0, 60)
	box.BackgroundColor3 = Theme.Card
	box.Font = Theme.Font
	box.TextSize = 30
	box.TextColor3 = Theme.Text
	box.PlaceholderText = "Zoo code"
	box.PlaceholderColor3 = Theme.TextSoft
	box.Text = ""
	box.ClearTextOnFocus = false
	box.Parent = parent
	Theme.Round(box, 999)
	Theme.Stroke(box, 3)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local clean = string.upper((string.gsub(box.Text, "[^%w]", "")))
		clean = string.sub(clean, 1, Config.Visiting.CodeLength)
		if clean ~= box.Text then
			box.Text = clean
		end
	end)
	local go = Theme.Button(parent, "Visit 🚌", Theme.Leaf, UDim2.fromOffset(160, 60), UDim2.new(1, -180, 0, y))
	go.Activated:Connect(function()
		onGo(box.Text)
	end)
end

local function open()
	local ok, result = call("Info")
	if not ok or type(result) ~= "table" then
		Popup.Toast(if type(result) == "string" then result else "Couldn't open visiting right now.")
		return
	end
	local info = result :: Info
	local visiting = info.Host ~= nil
	local popup = Popup.Open("VisitMenu", 560, if visiting then 470 else 400, {
		Title = if visiting then ("%s's zoo"):format(info.Host :: string) else "Visit a zoo",
		TitleColor = Theme.Sky,
	})
	local panel = popup.Panel

	local function go(code: string)
		local done, err = call("Go", code)
		if done then
			Popup.Toast("All aboard! Off to visit 🚌")
			popup:Close()
		elseif err then
			Popup.Toast(err)
		end
	end

	if visiting then
		local likes = Theme.Body(panel, ("💛 %d likes  ·  code %s"):format(info.Likes, info.HostCode or "?"), 18, UDim2.new(1, -80, 0, 26), UDim2.fromOffset(40, 50))
		likes.TextXAlignment = Enum.TextXAlignment.Left

		local ticket = Theme.Button(panel, "", Theme.Sun, UDim2.new(1, -80, 0, 64), UDim2.fromOffset(40, 92))
		local function paintTicket(used: boolean)
			ticket.Text = if used then "🎟 Ticket given today ✓" else ("🎟 Give Boost Ticket  (x%d for %d min)"):format(Config.Boost.Multiplier, Config.Boost.Minutes)
			ticket.BackgroundColor3 = if used then Theme.PanelDeep else Theme.Sun
			Theme.MaxText(ticket, 24, 14)
		end
		paintTicket(info.TicketUsed)
		ticket.Activated:Connect(function()
			local done, msg = call("Boost")
			if msg then
				Popup.Toast(msg)
			end
			if done then
				paintTicket(true)
			end
		end)

		local like = Theme.Button(panel, "", Theme.Berry, UDim2.new(0.5, -46, 0, 64), UDim2.fromOffset(40, 170))
		local function paintLike(liked: boolean)
			like.Text = if liked then "💛 Liked ✓" else "💛 Like"
			like.BackgroundColor3 = if liked then Theme.PanelDeep else Theme.Berry
		end
		paintLike(info.Liked)
		like.Activated:Connect(function()
			local done, msg = call("Like")
			if msg then
				Popup.Toast(msg)
			end
			if done then
				paintLike(true)
			end
		end)

		local home = Theme.Button(panel, "🏠 Go home", Theme.ButtonCream, UDim2.new(0.5, -46, 0, 64), UDim2.new(0.5, 6, 0, 170))
		home.Activated:Connect(function()
			local done, err = call("Home")
			if done then
				Popup.Toast("Heading home 🚌")
				popup:Close()
			elseif err then
				Popup.Toast(err)
			end
		end)

		local hop = Theme.Body(panel, "Visit another zoo:", 18, UDim2.new(1, -80, 0, 26), UDim2.fromOffset(40, 262))
		hop.TextXAlignment = Enum.TextXAlignment.Left
		codeBox(panel, 296, go)
		local note = Theme.Body(panel, "One Boost Ticket a day, only for other people's zoos.", 15, UDim2.new(1, -80, 0, 40), UDim2.fromOffset(40, 372))
		note.TextWrapped = true
	else
		local mine = Theme.Body(panel, "Your zoo code", 18, UDim2.new(1, -80, 0, 24), UDim2.fromOffset(40, 50))
		mine.TextXAlignment = Enum.TextXAlignment.Left
		local code = Theme.Label(panel, if info.Code ~= "" then info.Code else "…", UDim2.new(1, -80, 0, 64), UDim2.fromOffset(40, 78))
		code.TextSize = 54
		code.TextXAlignment = Enum.TextXAlignment.Left
		local likes = Theme.Chip(panel, ("💛 %d"):format(info.Likes), Theme.Sun, 20)
		likes.AnchorPoint = Vector2.new(1, 0)
		likes.Position = UDim2.new(1, -40, 0, 92)
		local share = Theme.Body(panel, if info.Code ~= ""
			then "Share it with friends so they can visit and give you Boost Tickets!"
			else "Your code appears once saving is on (in the live game).", 16, UDim2.new(1, -80, 0, 44), UDim2.fromOffset(40, 148))
		share.TextWrapped = true
		share.TextXAlignment = Enum.TextXAlignment.Left
		local visit = Theme.Body(panel, "Visit a friend's zoo:", 18, UDim2.new(1, -80, 0, 26), UDim2.fromOffset(40, 206))
		visit.TextXAlignment = Enum.TextXAlignment.Left
		codeBox(panel, 240, go)
		if info.Studio then
			local note = Theme.Body(panel, "Visiting only works in the live game, not in a Studio test.", 15, UDim2.new(1, -80, 0, 40), UDim2.fromOffset(40, 314))
			note.TextWrapped = true
		end
	end
end

local function clock(seconds: number): string
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

function VisitMenu.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "VisitButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 2
	gui.Parent = player:WaitForChild("PlayerGui")

	local button = Theme.IconButton(gui, "🚌", "Visit", Theme.Sky, 60)
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -32, 0.6, 0)
	button.Activated:Connect(function()
		if not player.PlayerGui:FindFirstChild("VisitMenu") then
			open()
		end
	end)

	-- Top chip: whose zoo this is (when visiting) and a running boost.
	local chip = Theme.Chip(gui, "", Theme.Sun, 18)
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, 64)
	chip.Visible = false
	task.spawn(function()
		while gui.Parent do
			local plots = Workspace:FindFirstChild("ZooPlots")
			local ownerId = if plots then plots:GetAttribute("OwnerId") else nil
			local visiting = type(ownerId) == "number" and ownerId ~= 0 and ownerId ~= player.UserId
			local untilTime = Workspace:GetAttribute("ZooBoostUntil")
			local left = if type(untilTime) == "number" then untilTime - Workspace:GetServerTimeNow() else 0
			local parts = {}
			if visiting then
				table.insert(parts, ("Visiting %s's zoo"):format(tostring(Workspace:GetAttribute("ZooOwnerName") or "a friend")))
			end
			if left > 0 then
				table.insert(parts, ("✨ x%d coins  %s"):format(Config.Boost.Multiplier, clock(left)))
			end
			chip.Text = table.concat(parts, "  ·  ")
			chip.Visible = #parts > 0
			task.wait(1)
		end
	end)
end

return VisitMenu
