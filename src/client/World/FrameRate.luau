--!strict
-- Decides how much detail this device can manage, from how smoothly the game is really running.
-- Feed it every frame's time; it moves Level up one step at a time while things are smooth, and
-- down when they aren't. After a step down it waits before trying again, longer each time, so
-- scenery never keeps popping in and out.

local FrameRate = {}

local WINDOW = 2 -- seconds measured at a time
local GOOD, GOOD_WINDOWS = 52, 2 -- frames a second, and for how many windows in a row
local BAD, BAD_WINDOWS = 40, 3
-- Level 0 takes away shadows and glow, so it's only for a real struggle (a phone in low power
-- mode is held to 30 frames a second, and that alone shouldn't do it).
local AWFUL, RECOVERED = 25, 45
local FIRST_WAIT, WAIT_GROWS = 60, 3 -- seconds before trying a level again after dropping it

export type Meter = {
	Level: number,
	Max: number,
	Clock: number,
	Time: number,
	Frames: number,
	Hitch: boolean,
	Good: number,
	Bad: number,
	Wait: number,
	RetryAt: number,
}

function FrameRate.New(level: number, max: number): Meter
	return {
		Level = level, Max = max, Clock = 0, Time = 0, Frames = 0, Hitch = false,
		Good = 0, Bad = 0, Wait = FIRST_WAIT, RetryAt = 0,
	}
end

-- One frame. Returns true when Level changed.
function FrameRate.Feed(m: Meter, dt: number): boolean
	m.Clock += dt
	if dt > 1 then
		-- The app was in the background, or something big loaded: start measuring afresh.
		m.Time, m.Frames, m.Hitch = 0, 0, false
		return false
	end
	m.Time += dt
	m.Frames += 1
	m.Hitch = m.Hitch or dt > 0.1
	if m.Time < WINDOW then
		return false
	end
	local fps, hitch = m.Frames / m.Time, m.Hitch
	m.Time, m.Frames, m.Hitch = 0, 0, false
	local good = fps >= (if m.Level == 0 then RECOVERED else GOOD) and not hitch
	local bad = fps < (if m.Level <= 1 then AWFUL else BAD)
	m.Good = if good then m.Good + 1 else 0
	m.Bad = if bad then m.Bad + 1 else 0
	if m.Bad >= BAD_WINDOWS and m.Level > 0 then
		m.Level -= 1
		m.Good, m.Bad = 0, 0
		m.RetryAt = m.Clock + m.Wait
		m.Wait *= WAIT_GROWS
		return true
	elseif m.Good >= GOOD_WINDOWS and m.Level < m.Max and m.Clock >= m.RetryAt then
		m.Level += 1
		m.Good, m.Bad = 0, 0
		return true
	end
	return false
end

return FrameRate
