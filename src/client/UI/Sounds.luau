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

-- Cam's own recordings go here: "rbxassetid://..." against a moment, and it plays instead of the
-- built-in stand-in. The lengths are what the gacha reveal is timed to (GachaReveal.luau).
local FILES: { [string]: string } = {
	ReelTick = "", -- under 0.1 s: a card passes the pointer
	LandCommon = "", -- 0.3 s
	LandUncommon = "", -- 0.5 s
	CrateUp = "", -- 0.5 s: the reel lands on a crate and it flies up
	CrateThud = "", -- 0.2 s
	CrateRattle = "", -- 0.6 s, looped; faster for purple and gold
	JumpEpic = "", -- 0.4 s: blue turns purple
	JumpLegendary = "", -- 0.6 s: purple turns gold
	Breath = "", -- 0.45 s: just before a gold crate opens
	OpenRare = "", -- about 1 s
	OpenEpic = "", -- about 1.5 s
	OpenLegendary = "", -- about 3 s
	Shower = "", -- about 2 s: stars and confetti raining down
	New = "", -- 0.2 s: the NEW! sticker
}

-- Plays Cam's sound for a moment, if there is one. loopFor = keep repeating for this long.
local function playFile(name: string, speed: number?, loopFor: number?): boolean
	local id = FILES[name]
	if not id or id == "" then
		return false
	end
	local level = Players.LocalPlayer:GetAttribute("SfxVol")
	local scale = if type(level) == "number" then level else 1
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = 0.5 * scale * LOUDNESS
	s.PlaybackSpeed = speed or 1
	s.Looped = loopFor ~= nil
	s.Parent = SoundService
	s:Play()
	task.delay(loopFor or 8, function()
		s:Destroy()
	end)
	return true
end

local function note(step: number): number
	return 2 ^ (step / 12)
end

-- A card passing the gacha pointer: a quiet plink that climbs the scale and wraps round.
function Sounds.Tick(index: number)
	if playFile("ReelTick") then
		return
	end
	local step = SCALE[(index % #SCALE) + 1]
	play(PING, 0.12, 0.55 * note(step), 22)
end

-- The reel lands: a short rising chime, longer and brighter for rarer animals.
local CHIME = { Common = 3, Uncommon = 3, Rare = 4, Epic = 5, Legendary = 6 }
function Sounds.Reveal(rarity: string)
	if playFile("Land" .. rarity) then
		return
	end
	local count = CHIME[rarity] or 3
	task.spawn(function()
		for i = 1, count do
			play(PING, 0.22, 0.6 * note(SCALE[i * 2 - 1] or 12), 14)
			task.wait(0.09)
		end
	end)
end

-- A run of notes: each is a step in semitones, `gap` seconds apart.
local function run(steps: { number }, gap: number, volume: number, base: number, soften: number)
	task.spawn(function()
		for _, step in steps do
			play(PING, volume, base * note(step), soften)
			task.wait(gap)
		end
	end)
end

-- The mystery crate's moments: Up, Thud, Rattle (level, seconds), Jump (level), Breath,
-- Open (level), Shower, New. Levels: 1 Rare, 2 Epic, 3 Legendary.
local RARITY = { "Rare", "Epic", "Legendary" }
function Sounds.Crate(moment: string, level: number?, seconds: number?)
	local n = level or 1
	local name = if moment == "Jump" or moment == "Open" then moment .. RARITY[n] else "Crate" .. moment
	if moment == "Breath" or moment == "Shower" or moment == "New" then
		name = moment
	end
	if playFile(name, if moment == "Rattle" then 0.85 + n * 0.15 else nil, if moment == "Rattle" then seconds or 0.6 else nil) then
		return
	end
	if moment == "Up" then
		run({ 0, 4, 7, 12 }, 0.07, 0.2, 0.6, 16)
	elseif moment == "Thud" then
		play(PING, 0.45, 0.22, 26)
	elseif moment == "Rattle" then
		local gap = 0.13 - n * 0.015
		local steps = {}
		for i = 1, math.floor((seconds or 0.6) / gap) do
			steps[i] = (n - 1) * 3 + (i % 2) * 2 + i * 0.4
		end
		run(steps, gap, 0.16 + n * 0.03, 0.34, 22)
	elseif moment == "Jump" then
		run(if n == 3 then { 0, 7, 12, 19, 24 } else { 0, 5, 12 }, 0.05, 0.28, 0.6, 12)
	elseif moment == "Breath" then
		run({ 0, 2, 4, 5, 7, 9 }, 0.07, 0.1, 0.9, 22)
	elseif moment == "Open" then
		play(PING, 0.5, 0.2, 24)
		local tunes = {
			{ 0, 4, 7, 12, 16 },
			{ 0, 4, 7, 12, 7, 12, 16, 19 },
			{ 0, 0, 0, 4, 7, 7, 12, 7, 12, 16, 19, 16, 19, 24 },
		}
		run(tunes[n], 0.09, 0.26, 0.6, 12)
	elseif moment == "Shower" then
		run({ 24, 21, 19, 26, 16, 24, 21, 28, 19, 24 }, 0.17, 0.09, 0.6, 16)
	elseif moment == "New" then
		run({ 12, 19 }, 0.07, 0.24, 0.7, 14)
	end
end

-- An animal pops into its enclosure: a soft low "bloop" that bends up.
function Sounds.Pop()
	play(PING, 0.3, 0.42, 24)
	task.delay(0.06, function()
		play(PING, 0.18, 0.63, 24)
	end)
end

return Sounds
