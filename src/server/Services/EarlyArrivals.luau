--!strict
-- The first player onto a new server can appear before the map is built. With no SpawnLocation
-- yet, Roblox drops them in the middle of the world, which on Zoo Island is the departures
-- hut's roof (Cam, 21 Dec). Once the map is up, this moves anyone who came early to the spawn.

local Players = game:GetService("Players")

local EarlyArrivals = {}

local SETTLE_SECONDS = 0.3 -- Roblox puts a new character in place just after creating it
local NEAR = 8 -- studs from the spawn that count as already there

-- Call once the spawn is in Workspace. Characters made after that find it by themselves.
function EarlyArrivals.MoveTo(spawnAt: CFrame)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			task.spawn(function()
				local root = character:WaitForChild("HumanoidRootPart", 10)
				task.wait(SETTLE_SECONDS)
				if not (root and root:IsA("BasePart") and character.Parent) then
					return
				end
				local away = (root.Position - spawnAt.Position) * Vector3.new(1, 0, 1)
				if away.Magnitude > NEAR then
					root.AssemblyLinearVelocity = Vector3.zero -- they may be mid-fall
					character:PivotTo(spawnAt * CFrame.new(0, 3.5, 0))
				end
			end)
		end
	end
end

return EarlyArrivals
