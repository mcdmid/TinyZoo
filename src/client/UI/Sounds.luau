--!strict
-- Soft UI sounds (Cam, 16 Dec: the gacha should sound soft and appealing, not like ticking,
-- and there's a gentle pop when an animal moves in). Built from Roblox's own short ping, pitched
-- to notes of a major pentatonic scale and softened with an equaliser that rolls off the
-- harsh top end, so it sounds like a little marimba or music box. No uploaded audio needed.

local SoundService = game:GetService("SoundService")

local Sounds = {}

local PING = "rbxasset://sounds/electronicpingshort.wav"
-- Major pentatonic steps (in semitones), so any run of notes sounds sweet together.
local SCALE = { 0, 2, 4, 7, 9, 12, 14, 16, 19, 21 }

local Players = game:GetService("Players")

-- Cam, 21 Dec: effects 20% louder with the slider at full.
local LOUDNESS = 1.2

local function play(id: string, volume: number, speed: number, soften: number?)
	-- Settings > Sound effects slider (0-1).
	local level = Players.LocalPlayer:GetAttribute("SfxVol")
	local scale = if type(level) == "number" then level else 1
	if scale <= 0 then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume * scale * LOUDNESS
	s.PlaybackSpeed = speed
	local eq = Instance.new("EqualizerSoundEffect")
	eq.HighGain = -(soften or 18)
	eq.MidGain = -4
	eq.LowGain = 2
	eq.Parent = s
	s.Parent = SoundService
	SoundService:PlayLocalSound(s)
	task.delay(3, function()
		s:Destroy()
	end)
end

local function note(step: number): number
	return 2 ^ (step / 12)
end

-- A card passing the gacha pointer: a quiet plink that climbs the scale and wraps round.
function Sounds.Tick(index: number)
	local step = SCALE[(index % #SCALE) + 1]
	play(PING, 0.12, 0.55 * note(step), 22)
end

-- The reel lands: a short rising chime, longer and brighter for rarer animals.
local CHIME = { Common = 3, Uncommon = 3, Rare = 4, Epic = 5, Legendary = 6 }
function Sounds.Reveal(rarity: string)
	local count = CHIME[rarity] or 3
	task.spawn(function()
		for i = 1, count do
			play(PING, 0.22, 0.6 * note(SCALE[i * 2 - 1] or 12), 14)
			task.wait(0.09)
		end
	end)
end

-- An animal pops into its enclosure: a soft low "bloop" that bends up.
function Sounds.Pop()
	play(PING, 0.3, 0.42, 24)
	task.delay(0.06, function()
		play(PING, 0.18, 0.63, 24)
	end)
end

return Sounds
