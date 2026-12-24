--!strict
-- Soft, warm, cosy lighting and a gentle day/night cycle, run on each player's own device.
--
-- Everyone sees the same time of day: it comes from the server clock, so nothing has to be
-- sent over the network. Each keyframe below sets the light colours for an hour of the day
-- and the lighting slides smoothly between them. Night is a soft blue dusk, never pitch
-- black (the audience is young, and the zoo should stay easy to play).
--
-- Mobile: this only changes Lighting properties and a few cheap post effects (colour
-- correction and a light bloom). It turns off depth of field, which is the costliest effect
-- on phones, and keeps sun rays faint. Config.DayNight turns the cycle off (fixed afternoon).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local DayNight = {}

local AIR = 0.2 -- how thick the haze is

type Key = {
	Hour: number,
	Ambient: Color3,
	Outdoor: Color3,
	Brightness: number,
	Tint: Color3,
	Exposure: number,
	Haze: Color3, -- atmosphere colour
	Decay: Color3,
	Shift: Color3, -- ColorShift_Top: the colour sunlight adds to lit tops
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Keyframes through the day (hours 0-24), in order. The last wraps to the first.
local KEYS: { Key } = {
	{ Hour = 0, Ambient = c(92, 98, 150), Outdoor = c(110, 118, 175), Brightness = 1.1, Tint = c(205, 214, 255), Exposure = 0.1, Haze = c(120, 130, 190), Decay = c(70, 80, 140), Shift = c(150, 170, 255) },
	{ Hour = 4.5, Ambient = c(92, 98, 150), Outdoor = c(110, 118, 175), Brightness = 1.1, Tint = c(205, 214, 255), Exposure = 0.1, Haze = c(120, 130, 190), Decay = c(70, 80, 140), Shift = c(150, 170, 255) },
	{ Hour = 6.2, Ambient = c(150, 118, 128), Outdoor = c(196, 150, 150), Brightness = 1.6, Tint = c(255, 222, 214), Exposure = 0.05, Haze = c(255, 196, 190), Decay = c(210, 140, 150), Shift = c(255, 190, 170) },
	{ Hour = 8.5, Ambient = c(122, 114, 104), Outdoor = c(140, 132, 120), Brightness = 2.1, Tint = c(255, 244, 228), Exposure = 0, Haze = c(255, 236, 214), Decay = c(240, 200, 170), Shift = c(255, 236, 200) },
	{ Hour = 15.5, Ambient = c(122, 114, 104), Outdoor = c(140, 132, 120), Brightness = 2.1, Tint = c(255, 244, 228), Exposure = 0, Haze = c(255, 236, 214), Decay = c(240, 200, 170), Shift = c(255, 236, 200) },
	{ Hour = 17.8, Ambient = c(160, 120, 108), Outdoor = c(210, 150, 122), Brightness = 1.7, Tint = c(255, 218, 186), Exposure = 0.05, Haze = c(255, 190, 150), Decay = c(230, 130, 110), Shift = c(255, 180, 130) },
	{ Hour = 19.6, Ambient = c(118, 104, 150), Outdoor = c(140, 122, 170), Brightness = 1.3, Tint = c(225, 210, 250), Exposure = 0.1, Haze = c(170, 140, 200), Decay = c(110, 90, 160), Shift = c(190, 160, 255) },
	{ Hour = 21.5, Ambient = c(92, 98, 150), Outdoor = c(110, 118, 175), Brightness = 1.1, Tint = c(205, 214, 255), Exposure = 0.1, Haze = c(120, 130, 190), Decay = c(70, 80, 140), Shift = c(150, 170, 255) },
}

-- Real seconds -> hour of the day. Daytime (6:00-18:00) takes DayMinutes and the rest
-- (dusk, night, dawn) takes NightMinutes, so most play happens in daylight.
local function hourAt(t: number, clockOnly: boolean?): number
	local cfg = Config.DayNight
	if not cfg.Enabled and not clockOnly then
		return cfg.FixedHour
	end
	local day, night = cfg.DayMinutes * 60, cfg.NightMinutes * 60
	local phase = t % (day + night)
	if phase < day then
		return 6 + 12 * phase / day
	end
	return (18 + 12 * (phase - day) / night) % 24
end

local function blend(hour: number): Key
	for i = 1, #KEYS do
		local a = KEYS[i]
		local b = KEYS[i + 1] or KEYS[1]
		local bHour = if i == #KEYS then 24 else b.Hour
		if hour >= a.Hour and hour <= bHour then
			local t = if bHour > a.Hour then (hour - a.Hour) / (bHour - a.Hour) else 0
			t = t * t * (3 - 2 * t) -- smoothstep, so changes ease in and out
			return {
				Hour = hour,
				Ambient = a.Ambient:Lerp(b.Ambient, t),
				Outdoor = a.Outdoor:Lerp(b.Outdoor, t),
				Brightness = a.Brightness + (b.Brightness - a.Brightness) * t,
				Tint = a.Tint:Lerp(b.Tint, t),
				Exposure = a.Exposure + (b.Exposure - a.Exposure) * t,
				Haze = a.Haze:Lerp(b.Haze, t),
				Decay = a.Decay:Lerp(b.Decay, t),
				Shift = a.Shift:Lerp(b.Shift, t),
			}
		end
	end
	return KEYS[1]
end

local function effect<T>(className: string, name: string): T
	local found = Lighting:FindFirstChildOfClass(className)
	if found then
		return (found :: any) :: T
	end
	local made = Instance.new(className :: any)
	made.Name = name
	made.Parent = Lighting
	return (made :: any) :: T
end

-- The hour of the day right now (0-24), the same on every device.
function DayNight.Hour(): number
	return hourAt(Workspace:GetServerTimeNow())
end

-- The hour on the zoo's clock, which keeps running even when the sky is fixed to daytime
-- (Config.DayNight.Enabled = false). The music follows this, so it still changes through
-- the day.
function DayNight.ClockHour(): number
	return hourAt(Workspace:GetServerTimeNow(), true)
end

function DayNight.IsNight(): boolean
	local hour = DayNight.Hour()
	return hour >= 19.5 or hour < 5.5
end

-- While a won crate opens on its own stage (UI/RevealScene), the light is a plain soft daylight.
local studio = false
local elapsed = math.huge -- since the sky was last updated

function DayNight.Studio(on: boolean)
	studio = on
	elapsed = math.huge -- the zoo's own light comes back at once
	local grade = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if grade then
		grade.Enabled = not on
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Density = if on then 0 else AIR
	end
	if on then
		Lighting.ClockTime = 14.5
		Lighting.Ambient = Color3.fromRGB(165, 165, 165)
		Lighting.OutdoorAmbient = Color3.fromRGB(165, 165, 165)
		Lighting.Brightness = 1.9
		Lighting.ExposureCompensation = 0
		Lighting.ColorShift_Top = Color3.new()
		Lighting.ColorShift_Bottom = Color3.new()
	end
end

function DayNight.Start()
	-- Soft, even light: gentle shadows, no shiny highlights, a little warmth everywhere.
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0
	Lighting.ShadowSoftness = 0.6
	Lighting.GeographicLatitude = 30

	for _, child in Lighting:GetChildren() do
		if child:IsA("DepthOfFieldEffect") or child:IsA("BlurEffect") then
			child.Enabled = false -- costly on phones, and it blurred the zoo when looking down
		end
	end
	local bloom = effect("BloomEffect", "SoftBloom") :: BloomEffect
	bloom.Intensity = 0.25
	bloom.Size = 20
	bloom.Threshold = 1.6
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = 0.04
		rays.Spread = 0.6
	end
	local grade = effect("ColorCorrectionEffect", "CosyGrade") :: ColorCorrectionEffect
	grade.Saturation = 0.08
	-- (16 Dec: a little more contrast and less ambient/haze, so the path and floor textures
	-- keep their detail; Cam found the paths looked flatter under the new light.)
	grade.Contrast = 0.1
	local atmosphere = effect("Atmosphere", "CosyAir") :: Atmosphere
	atmosphere.Density = AIR
	atmosphere.Offset = 0.1
	atmosphere.Glare = 0.1
	atmosphere.Haze = 0.3

	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if studio or elapsed < 0.25 then
			return -- four updates a second is plenty for a slow sky
		end
		elapsed = 0
		local hour = hourAt(Workspace:GetServerTimeNow())
		local k = blend(hour)
		Lighting.ClockTime = hour
		Lighting.Ambient = k.Ambient
		Lighting.OutdoorAmbient = k.Outdoor
		Lighting.Brightness = k.Brightness
		Lighting.ExposureCompensation = k.Exposure
		Lighting.ColorShift_Top = k.Shift
		Lighting.ColorShift_Bottom = k.Ambient
		grade.TintColor = k.Tint
		atmosphere.Color = k.Haze
		atmosphere.Decay = k.Decay
	end)
end

return DayNight
