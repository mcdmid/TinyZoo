--!strict
-- Soft UI sounds (Cam, 16 Dec: the gacha should sound soft and appealing, not like ticking,
-- and there's a gentle pop when an animal moves in). Built from Roblox's own short ping, pitched
-- to notes of a major pentatonic scale and softened with an equaliser that rolls off the
-- harsh top end, so it sounds like a little marimba or music box. No uploaded audio needed.

local ContentProvider = game:GetService("ContentProvider")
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
	CrateUp = "", -- 0.5 s: the reel lands on a crate and it flies up (every roll)
	CrateThud = "", -- 0.2 s
	CrateRattle = "", -- 0.6 s, looped; faster the rarer it gets
	JumpUncommon = "", -- 0.3 s: grey turns green
	JumpRare = "", -- 0.3 s: green turns blue
	JumpEpic = "", -- 0.4 s: blue turns purple
	JumpLegendary = "", -- 0.6 s: purple turns gold
	Breath = "", -- 0.45 s: just before a gold crate opens
	OpenCommon = "", -- 0.3 s
	OpenUncommon = "", -- 0.5 s
	OpenRare = "", -- about 1 s
	OpenEpic = "", -- about 1.5 s
	OpenLegendary = "", -- about 3 s
	Shower = "", -- about 2 s: stars and confetti raining down
	New = "", -- 0.2 s: the NEW! sticker
}

-- Zookeeper Nikki's mumble speech (Cam, 23 Dec): eight short syllables, "rbxassetid://...".
-- Dialogue strings them together while her words appear. Empty ones are left out.
local NIKKI: { string } = { "", "", "", "", "", "", "", "" }
local NIKKI_VOLUME = 0.2 -- under the music (Config.Music.Volume is 0.35)

local building: { Sound } = {} -- the crate's rattle and held breath, cut short when it opens

-- Downloads every recording up front, so none of them plays late the first time.
function Sounds.Load()
	local list: { Instance } = {}
	local function add(id: string)
		if id ~= "" then
			local s = Instance.new("Sound")
			s.SoundId = id
			table.insert(list, s)
		end
	end
	for _, id in FILES do
		add(id)
	end
	for _, id in NIKKI do
		add(id)
	end
	if #list > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(list)
			end)
		end)
	end
end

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
	if name == "CrateRattle" or name == "Breath" then
		table.insert(building, s)
	end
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

-- A run of notes: each is a step in semitones, `gap` seconds apart.
local function run(steps: { number }, gap: number, volume: number, base: number, soften: number)
	task.spawn(function()
		for _, step in steps do
			play(PING, volume, base * note(step), soften)
			task.wait(gap)
		end
	end)
end

-- The daily gift opens: a short rising chime.
function Sounds.Gift()
	run({ 0, 4, 9, 14, 19 }, 0.09, 0.22, 0.6, 14)
end

-- The mystery crate's moments: Up, Thud, Rattle (level, seconds), Jump (level), Breath,
-- Open (level), Shower, New. Levels: 1 Common to 5 Legendary.
local RARITY = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }
function Sounds.Crate(moment: string, level: number?, seconds: number?)
	local n = level or 1
	if moment == "Open" then
		for _, s in building do
			s:Destroy()
		end
		table.clear(building)
	end
	local name = if moment == "Jump" or moment == "Open" then moment .. RARITY[n] else "Crate" .. moment
	if moment == "Breath" or moment == "Shower" or moment == "New" then
		name = moment
	end
	if playFile(name, if moment == "Rattle" then 0.7 + n * 0.12 else nil, if moment == "Rattle" then seconds or 0.6 else nil) then
		return
	end
	if moment == "Up" then
		run({ 0, 4, 7, 12 }, 0.07, 0.2, 0.6, 16)
	elseif moment == "Thud" then
		play(PING, 0.45, 0.22, 26)
	elseif moment == "Rattle" then
		local gap = 0.14 - n * 0.01
		local steps = {}
		for i = 1, math.floor((seconds or 0.6) / gap) do
			steps[i] = (n - 1) * 2 + (i % 2) * 2 + i * 0.4
		end
		run(steps, gap, 0.13 + n * 0.022, 0.32, 22)
	elseif moment == "Jump" then
		run(if n == 5 then { 0, 7, 12, 19, 24 } elseif n == 4 then { 0, 5, 12 } else { (n - 2) * 2, 7 }, 0.05, 0.12 + n * 0.035, 0.6, 12)
	elseif moment == "Breath" then
		run({ 0, 2, 4, 5, 7, 9 }, 0.07, 0.1, 0.9, 22)
	elseif moment == "Open" then
		play(PING, 0.2 + n * 0.06, 0.2, 24)
		local tunes = {
			{ 0, 7 },
			{ 0, 4, 12 },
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

-- One of Nikki's syllables, a touch higher or lower each time and never the same one twice running.
local lastSyllable = 0
function Sounds.Mumble()
	local level = Players.LocalPlayer:GetAttribute("SfxVol")
	local scale = if type(level) == "number" then level else 1
	local ready: { number } = {}
	for i, id in NIKKI do
		if id ~= "" and i ~= lastSyllable then
			table.insert(ready, i)
		end
	end
	if #ready == 0 or scale <= 0 then
		return
	end
	lastSyllable = ready[math.random(#ready)]
	local s = Instance.new("Sound")
	s.SoundId = NIKKI[lastSyllable]
	s.Volume = NIKKI_VOLUME * scale * LOUDNESS
	s.PlaybackSpeed = 0.94 + math.random() * 0.14
	s.Parent = SoundService
	s:Play()
	task.delay(2, function()
		s:Destroy()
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
