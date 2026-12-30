--!strict
-- Filming the store page's gameplay video (Cam, 24 Dec). Studio only, and off unless someone
-- types this in Studio's command bar before pressing Play:
--     workspace:SetAttribute("StoreVideo", "Zoo")      -- or "Island" for Zoo Island,
--                                                    or "Test" for a quick try in the zoo,
--                                                    or "Check" to try out the recorder,
--                                                    or "Play" for normal play in the showcase zoo
-- and turns it off again afterwards with:
--     workspace:SetAttribute("StoreVideo", nil)
--
-- While it's on, the test plays in a showcase zoo (server/StudioTools/FilmZoo) that lives in
-- memory only: no DataStore is opened, so nobody's save or billboard card is read or written.
-- client/World/Film then plays the shots by itself.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local StoreVideo = {}

-- The animal the filmed crate holds.
StoreVideo.Star = "GiantPanda"

-- "" (off), "Zoo", "Test" (a few of the zoo shots, sooner), "Check" and "Play" (World/Film) or "Island". Always "" in the live game.
function StoreVideo.Mode(): string
	if not RunService:IsStudio() then
		return ""
	end
	local mode = Workspace:GetAttribute("StoreVideo")
	return if mode == "Zoo" or mode == "Test" or mode == "Check" or mode == "Play" or mode == "Island" then mode :: string else ""
end

function StoreVideo.On(): boolean
	return StoreVideo.Mode() ~= ""
end

return StoreVideo
