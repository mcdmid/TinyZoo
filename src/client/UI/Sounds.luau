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
	ReelTick = "rbxassetid://126384277291842", -- under 0.1 s: a card passes the pointer
	CrateUp = "rbxassetid://107270151512946", -- 0.5 s: the reel lands on a crate and it flies up (every roll)
	CrateThud = "rbxassetid://117976306419027", -- 0.2 s
	CrateRattle = "rbxassetid://120481149789279", -- 0.6 s, looped; faster the rarer it gets
	JumpUncommon = "rbxassetid://93461691342773", -- 0.3 s: grey turns green
	JumpRare = "rbxassetid://91722790141316", -- 0.3 s: green turns blue
	JumpEpic = "rbxassetid://85893987760051", -- 0.4 s: blue turns purple
	JumpLegendary = "rbxassetid://111803502393800", -- 0.6 s: purple turns gold
	Breath = "rbxassetid://136854966512912", -- 0.45 s: just before a gold crate opens
	OpenCommon = "rbxassetid://135959361143287", -- 0.3 s
	OpenUncommon = "rbxassetid://103215790798635", -- 0.5 s
	OpenRare = "rbxassetid://106400098866956", -- about 1 s
	OpenEpic = "rbxassetid://96543176323105", -- about 1.5 s
	OpenLegendary = "rbxassetid://124089309849519", -- about 3 s
	Shower = "rbxassetid://99717320929815", -- about 2 s: stars and confetti raining down
	New = "rbxassetid://139752780744973", -- 0.2 s: the NEW! sticker
}

-- Zookeeper Nikki's mumble speech (Cam, 23 Dec): eight short syllables, "rbxassetid://...".
-- Dialogue strings them together while her words appear. Empty ones are left out.
local NIKKI: { string } = {
	"rbxassetid://91860847050544",
	"rbxassetid://98249795559787",
	"rbxassetid://102186766546694",
	"rbxassetid://107383066533337",
	"rbxassetid://113963895848680",
	"rbxassetid://129818421067727",
	"rbxassetid://84448267478891",
	"rbxassetid://79635739048259",
}
local syllableSeconds: { [string]: number } = {} -- how long each one is, once downloaded
local NIKKI_VOLUME = 0.2 -- under the music (Config.Music.Volume is 0.35)

-- Building the zoo (Cam, 24 Dec: as close to Animal Crossing as possible, and an enclosure should
-- land heavy and satisfying). The files are already balanced against each other, the enclosure
-- loudest, so they share one volume. Vary is how far the pitch wanders. Calls closer together than
-- Gap seconds play once, unless Run says how many can wait their turn: a long path patters along
-- instead of piling up.
type BuildSound = { Id: string, Vary: number, Gap: number, Run: number? }
local BUILD_VOLUME = 0.6
local BUILD: { [string]: BuildSound } = {
	PlaceEnclosure = { Id = "rbxassetid://131993601507898", Vary = 0, Gap = 1 }, -- 1 s
	PlaceBuilding = { Id = "rbxassetid://115669002650469", Vary = 0, Gap = 0.1 }, -- 0.55 s
	PlaceDecor = { Id = "rbxassetid://118027442386358", Vary = 0.06, Gap = 0.05 }, -- 0.28 s
	PlacePath = { Id = "rbxassetid://121823061943537", Vary = 0.06, Gap = 0.07, Run = 6 }, -- 0.13 s, one a tile
	PickUp = { Id = "rbxassetid://92939990174659", Vary = 0, Gap = 0.05 }, -- 0.26 s
	Turn = { Id = "rbxassetid://79914087840144", Vary = 0.06, Gap = 0.03 }, -- 0.11 s
	Remove = { Id = "rbxassetid://94785456312779", Vary = 0, Gap = 0.2 }, -- 0.38 s
	CantPlace = { Id = "rbxassetid://113533535053362", Vary = 0, Gap = 0.35 }, -- 0.27 s
}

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
	for _, sound in BUILD do
		add(sound.Id)
	end
	if #list > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(list)
			end)
			for _, s in list do
				syllableSeconds[(s :: Sound).SoundId] = (s :: Sound).TimeLength
			end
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
-- Returns how long to wait before the next, so they run together like the sample Cam liked.
local lastSyllable = 0
function Sounds.Mumble(): number
	local level = Players.LocalPlayer:GetAttribute("SfxVol")
	local scale = if type(level) == "number" then level else 1
	local ready: { number } = {}
	for i, id in NIKKI do
		if id ~= "" and i ~= lastSyllable then
			table.insert(ready, i)
		end
	end
	if #ready == 0 or scale <= 0 then
		return 0.12
	end
	lastSyllable = ready[math.random(#ready)]
	local s = Instance.new("Sound")
	s.SoundId = NIKKI[lastSyllable]
	s.Volume = NIKKI_VOLUME * scale * LOUDNESS
	s.PlaybackSpeed = 0.94 + math.random() * 0.12
	s.Parent = SoundService
	s:Play()
	task.delay(2, function()
		s:Destroy()
	end)
	local seconds = syllableSeconds[s.SoundId] or 0
	return (if seconds > 0 then seconds else 0.13) / s.PlaybackSpeed * 0.93
end

local lastBuild: { [string]: number } = {}
local waiting: { [string]: number } = {} -- path tiles still to be heard

-- A building moment (see BUILD). count = how many at once (path tiles).
function Sounds.Build(name: string, count: number?)
	local sound = BUILD[name]
	if not sound or sound.Id == "" then
		return
	end
	local function once()
		local level = Players.LocalPlayer:GetAttribute("SfxVol")
		local scale = if type(level) == "number" then level else 1
		if scale <= 0 then
			return
		end
		local s = Instance.new("Sound")
		s.SoundId = sound.Id
		s.Volume = BUILD_VOLUME * scale * LOUDNESS
		s.PlaybackSpeed = 1 + (math.random() * 2 - 1) * sound.Vary
		s.Parent = SoundService
		s:Play()
		task.delay(3, function()
			s:Destroy()
		end)
	end
	local most = sound.Run
	if most then
		local running = waiting[name] ~= nil
		waiting[name] = math.min((waiting[name] or 0) + (count or 1), most)
		if not running then
			task.spawn(function()
				while waiting[name] > 0 do
					waiting[name] -= 1
					once()
					task.wait(sound.Gap)
				end
				waiting[name] = nil
			end)
		end
		return
	end
	local now = os.clock()
	if now - (lastBuild[name] or -math.huge) >= sound.Gap then
		lastBuild[name] = now
		once()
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
