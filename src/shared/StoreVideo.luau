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
	return if mode == "TikTok1" or mode == "TikTok2" or mode == "TikTok3" or mode == "TikTokCheck" or mode == "Zoo" or mode == "Test" or mode == "Check" or mode == "Play" or mode == "Island" then mode :: string else ""
end

function StoreVideo.On(): boolean
	return StoreVideo.Mode() ~= ""
end

-- "TikTok1", "TikTok2" and "TikTok3" (World/FilmTikTok) film upright videos for TikTok, in a 9:16
-- strip down the middle of the game view. "TikTokCheck" tries out the recorder for them.
function StoreVideo.TikTok(): boolean
	return string.sub(StoreVideo.Mode(), 1, 6) == "TikTok"
end

-- The part of the screen that's filmed: all of it, except for TikTok.
function StoreVideo.Frame(screen: Vector2): Vector2
	if StoreVideo.TikTok() then
		return Vector2.new(math.min(screen.X, screen.Y * 9 / 16), screen.Y)
	end
	return screen
end

return StoreVideo
