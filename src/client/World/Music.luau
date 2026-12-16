--!strict
-- Background music: each part of the day (Config.Music.Periods: morning, midday, afternoon,
-- night) has its own tracks from Cam's royalty-free pack, matched to the hour. Tracks play
-- shuffled with a gap between them, and fade out when the time of day moves on so the next
-- part's music can start. Played only on this device, quietly. The Settings menu's music
-- slider sets the "MusicVol" attribute (0-1) (saved with the player's data).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local DayNight = require(script.Parent:WaitForChild("DayNight"))

local Music = {}

type Period = { Name: string, From: number, To: number, Tracks: { { File: string, Id: number } } }

local function inPeriod(p: Period, hour: number): boolean
	if p.From <= p.To then
		return hour >= p.From and hour < p.To
	end
	return hour >= p.From or hour < p.To -- wraps past midnight
end

local function ids(p: Period): { string }
	local list = {}
	for _, track in p.Tracks do
		if track.Id ~= 0 then
			table.insert(list, "rbxassetid://" .. track.Id)
		end
	end
	return list
end

local function current(): (string?, { string })
	local hour = DayNight.ClockHour()
	for _, p in Config.Music.Periods do
		if inPeriod(p, hour) then
			return p.Name, ids(p)
		end
	end
	return nil, {}
end

local function shuffled(list: { string }): { string }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = math.random(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

-- True if any track has an id yet.
function Music.HasTracks(): boolean
	for _, p in Config.Music.Periods do
		if #ids(p) > 0 then
			return true
		end
	end
	return false
end

function Music.Start()
	if not Music.HasTracks() then
		return
	end
	local cfg = Config.Music
	local player = Players.LocalPlayer
	local sound = Instance.new("Sound")
	sound.Name = "ZooMusic"
	sound.Volume = 0
	sound.Parent = SoundService

	local function wanted(): number
		local level = player:GetAttribute("MusicVol")
		return cfg.Volume * (if type(level) == "number" then level else 1)
	end
	local function fadeTo(volume: number, seconds: number)
		local tween = TweenService:Create(sound, TweenInfo.new(seconds), { Volume = volume })
		tween:Play()
		tween.Completed:Wait()
	end
	player:GetAttributeChangedSignal("MusicVol"):Connect(function()
		TweenService:Create(sound, TweenInfo.new(0.25), { Volume = if sound.IsPlaying then wanted() else 0 }):Play()
	end)

	task.spawn(function()
		local queues: { [string]: { string } } = {}
		while true do
			local name, list = current()
			if not name or #list == 0 then
				task.wait(5)
				continue
			end
			local queue = queues[name]
			if not queue or #queue == 0 then
				queue = shuffled(list)
				queues[name] = queue
			end
			sound.SoundId = table.remove(queue, 1) :: string
			sound.TimePosition = 0
			sound:Play()
			fadeTo(wanted(), cfg.FadeSeconds)
			-- Play to the end, or fade out early when the part of the day changes.
			while sound.IsPlaying do
				task.wait(1)
				if current() ~= name then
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
