--!strict
-- The zoo passport (Cam, 16 Dec): a stamp for every different zoo you visit, plus one for
-- Zoo Island. Stamps live in Data.Stamps { U = owner UserId (0 = Zoo Island), N = name,
-- D = UTC day }. Reaching a milestone (Config.Passport.Milestones) gives x2 zoo income for
-- RewardMinutes, which starts at once (and runs in your own zoo; it's real time).
-- The client's 📔 Passport button reads the stamps through the Passport remote.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PlayerData = require(script.Parent:WaitForChild("PlayerData"))

local PassportService = {}

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local notice = remotes:WaitForChild("Notice") :: RemoteEvent

local PlotService: any = nil -- zoo servers only

local function waitForData(player: Player): PlayerData.Data?
	for _ = 1, 60 do
		if not player.Parent then
			return nil
		end
		local data = PlayerData.Get(player)
		if data then
			return data
		end
		task.wait(1)
	end
	return nil
end

-- Next milestone after `claimed` rewards, or nil when they're all done.
function PassportService.NextMilestone(claimed: number): number?
	return Config.Passport.Milestones[claimed + 1]
end

-- Adds a stamp (once per zoo). Returns true if it was new.
function PassportService.Stamp(player: Player, userId: number, name: string): boolean
	local data = PlayerData.Get(player)
	if not data or userId == player.UserId then
		return false
	end
	for _, stamp in data.Stamps do
		if stamp.U == userId then
			return false
		end
	end
	if #data.Stamps >= Config.Passport.MaxStamps then
		return false
	end
	table.insert(data.Stamps, { U = userId, N = string.sub(name, 1, 40), D = os.time() // 86400 })
	local msg = ("📔 New passport stamp: %s!"):format(if userId == 0 then "Zoo Island" else name .. "'s zoo")
	local goal = PassportService.NextMilestone(data.StampRewards)
	if goal and #data.Stamps >= goal then
		data.StampRewards += 1
		data.ZooBoostUntil = math.max(os.time(), data.ZooBoostUntil or 0) + Config.Passport.RewardMinutes * 60
		msg ..= (" %d stamps: your zoo earns x%d for %d minutes 🎉"):format(
			goal,
			Config.DailyGift.IncomeMultiplier,
			Config.Passport.RewardMinutes
		)
	end
	PlayerData.Refresh(player)
	notice:FireClient(player, msg)
	return true
end

local function joined(player: Player)
	task.wait(6) -- let the zoo find its keeper first
	if not waitForData(player) then
		return
	end
	if Workspace:GetAttribute("ServerMode") == "Hub" then
		PassportService.Stamp(player, 0, "Zoo Island")
		return
	end
	local id = PlotService and PlotService.ZooUserId()
	if id and id ~= player.UserId then
		PassportService.Stamp(player, id, PlotService.ZooName() or "A keeper")
	end
end

function PassportService.Start(serverMode: string)
	if serverMode == "Zoo" then
		PlotService = require(script.Parent:WaitForChild("PlotService"))
	end
	local remote = Instance.new("RemoteFunction")
	remote.Name = "Passport"
	remote.OnServerInvoke = function(player: Player): any
		local data = PlayerData.Get(player)
		if not data then
			return nil
		end
		return { Stamps = data.Stamps, Next = PassportService.NextMilestone(data.StampRewards) }
	end
	remote.Parent = remotes
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
end

return PassportService
