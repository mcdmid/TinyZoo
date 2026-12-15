--!strict
-- Background music: a shuffled daytime playlist, and a night one that fades in as the sky
-- goes dark (Config.Music; tracks are Cam's royalty-free pack, uploaded to Roblox). Played
-- only on this device, quietly, with a gap between tracks. The Settings menu's music
-- switch sets the "MusicOn" attribute (saved with the player's data).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local DayNight = require(script.Parent:WaitForChild("DayNight"))

local Music = {}

local function shuffled(list: { string }): { string }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = math.random(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

function Music.Start()
	local cfg = Config.Music
	if #cfg.Day == 0 and #cfg.Night == 0 then
		return -- no tracks yet
	end
	local player = Players.LocalPlayer
	local sound = Instance.new("Sound")
	sound.Name = "ZooMusic"
	sound.Volume = 0
	sound.Parent = SoundService

	local function wanted(): number
		return if player:GetAttribute("MusicOn") == false then 0 else cfg.Volume
	end
	local function fadeTo(volume: number, seconds: number)
		local tween = TweenService:Create(sound, TweenInfo.new(seconds), { Volume = volume })
		tween:Play()
		tween.Completed:Wait()
	end
	player:GetAttributeChangedSignal("MusicOn"):Connect(function()
		TweenService:Create(sound, TweenInfo.new(0.6), { Volume = if sound.IsPlaying then wanted() else 0 }):Play()
	end)

	task.spawn(function()
		local queues: { [string]: { string } } = {}
		while true do
			local period = if DayNight.IsNight() and #cfg.Night > 0 then "Night" else "Day"
			local list = if period == "Night" then cfg.Night else cfg.Day
			if #list == 0 then
				task.wait(5)
				continue
			end
			local queue = queues[period]
			if not queue or #queue == 0 then
				queue = shuffled(list)
				queues[period] = queue
			end
			sound.SoundId = table.remove(queue, 1) :: string
			sound.TimePosition = 0
			sound:Play()
			fadeTo(wanted(), cfg.FadeSeconds)
			-- Play to the end, or fade out early if day turns to night (or back).
			while sound.IsPlaying do
				task.wait(1)
				local nowPeriod = if DayNight.IsNight() and #cfg.Night > 0 then "Night" else "Day"
				if nowPeriod ~= period then
					break
				end
				if sound.TimeLength > 0 and sound.TimeLength - sound.TimePosition < cfg.FadeSeconds then
					break
				end
			end
			fadeTo(0, cfg.FadeSeconds)
			sound:Stop()
			task.wait(cfg.GapSeconds)
		end
	end)
end

return Music
