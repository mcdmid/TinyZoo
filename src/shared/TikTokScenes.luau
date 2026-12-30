--!strict
-- The TikTok shots (Cam, 30 Dec: footage for 20 videos), Studio only: World/FilmTikTok plays them.
--
-- Two kinds. A Flight just moves the camera through the zoo. A Scene is a little staged moment in
-- one enclosure: real animals of that enclosure's own zone, moving the way animals move in the
-- game (walk with a hop, turn, jump onto blocks, swim, hide in a den), but told where to go.
--
-- Everything is worked out from the time alone, so a shot plays the same every take, and dances
-- keep exactly to their beat. Scenes use the enclosure's own frame, seen by a visitor on the path:
-- R = studs to the right, D = studs towards the visitor, Y = studs up from the floor. A Turn of 0
-- faces the visitor, 90 faces their right, 180 faces away.

export type Pose = { R: number, D: number, Y: number, Turn: number }
export type Actor = { Id: string, At: (number) -> Pose, Swims: boolean? }
export type View = { At: Vector3, Look: Vector3, Fov: number } -- Vector3 = (R, Y, D) in a scene, or the world in a flight
export type Scene = {
	Name: string,
	Pen: string, -- a key in server/StudioTools/TikTokZoos
	Seconds: number,
	From: View,
	To: View,
	Actors: { Actor },
	Eyes: { From: number, Till: number, Blinks: { number } }?, -- eyes in the enclosure's den
}
export type Flight = { Name: string, Seconds: number, From: View, To: View }

local TikTokScenes = {}

local HOP = 0.35 -- Config.Animals.HopHeight
local STRIDE = 2.2 -- how fast the hop goes for each stud walked, as AnimalService does it

local function view(r: number, y: number, d: number, lr: number, ly: number, ld: number, fov: number): View
	return { At = Vector3.new(r, y, d), Look = Vector3.new(lr, ly, ld), Fov = fov }
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function between(a: number, b: number, t: number): number
	return a + (b - a) * smooth(t)
end

-- The short way round from one turn to another.
local function turned(a: number, b: number, t: number): number
	return a + ((b - a + 180) % 360 - 180) * smooth(t)
end

-- A list of things to do, one after another ------------------------------------

type Step = { From: number, Till: number, Play: (number) -> Pose }

export type Script = {
	Wait: (self: Script, seconds: number) -> Script,
	Walk: (self: Script, r: number, d: number, speed: number?) -> Script, -- turns that way first
	Slide: (self: Script, r: number, d: number, seconds: number) -> Script, -- sidesteps, still facing the same way
	Face: (self: Script, turn: number, seconds: number?) -> Script,
	Spin: (self: Script, seconds: number, turns: number?) -> Script,
	Hop: (self: Script, times: number, height: number, seconds: number) -> Script, -- seconds each
	Jump: (self: Script, r: number, d: number, y: number, seconds: number?) -> Script, -- up or down a block
	Till: (self: Script, clock: number) -> Script, -- waits until then
	At: (number) -> Pose,
}

local function begin(r: number, d: number, turn: number): Script
	local steps: { Step } = {}
	local now: Pose = { R = r, D = d, Y = 0, Turn = turn }
	local first = now
	local clock = 0
	local s = {} :: Script
	local function add(seconds: number, last: Pose, play: (number) -> Pose): Script
		if seconds > 0 then
			table.insert(steps, { From = clock, Till = clock + seconds, Play = play })
			clock += seconds
		end
		now = last
		return s
	end
	function s.Wait(_: Script, seconds: number): Script
		local a = now
		return add(seconds, a, function()
			return a
		end)
	end
	function s.Till(self: Script, at: number): Script
		return self:Wait(at - clock)
	end
	function s.Face(_: Script, to: number, seconds: number?): Script
		local a, length = now, seconds or 0.35
		return add(length, { R = a.R, D = a.D, Y = a.Y, Turn = to }, function(t)
			return { R = a.R, D = a.D, Y = a.Y, Turn = turned(a.Turn, to, t / length) }
		end)
	end
	function s.Spin(_: Script, seconds: number, turns: number?): Script
		local a = now
		return add(seconds, a, function(t)
			return { R = a.R, D = a.D, Y = a.Y, Turn = a.Turn + 360 * (turns or 1) * smooth(t / seconds) }
		end)
	end
	function s.Walk(self: Script, toR: number, toD: number, speed: number?): Script
		local v = speed or 2.5
		local heading = math.deg(math.atan2(toR - now.R, toD - now.D))
		local swing = math.abs((heading - now.Turn + 180) % 360 - 180)
		if swing > 20 then
			self:Face(heading, 0.15 + swing / 500)
		end
		local a = now
		local far = math.sqrt((toR - a.R) ^ 2 + (toD - a.D) ^ 2)
		local seconds = far / v
		return add(seconds, { R = toR, D = toD, Y = a.Y, Turn = heading }, function(t)
			local k = t / seconds
			local fade = math.min(1, (seconds - t) * 5) -- the last hop lands
			return {
				R = a.R + (toR - a.R) * k,
				D = a.D + (toD - a.D) * k,
				Y = a.Y + math.abs(math.sin(t * v * STRIDE)) * HOP * fade,
				Turn = turned(a.Turn, heading, t / 0.2),
			}
		end)
	end
	function s.Slide(_: Script, toR: number, toD: number, seconds: number): Script
		local a = now
		return add(seconds, { R = toR, D = toD, Y = a.Y, Turn = a.Turn }, function(t)
			local k = t / seconds
			return { R = between(a.R, toR, k), D = between(a.D, toD, k), Y = a.Y + math.abs(math.sin(k * math.pi * 2)) * 0.25, Turn = a.Turn }
		end)
	end
	function s.Hop(_: Script, times: number, height: number, seconds: number): Script
		local a = now
		return add(times * seconds, a, function(t)
			local k = (t / seconds) % 1
			return { R = a.R, D = a.D, Y = a.Y + 4 * height * k * (1 - k), Turn = a.Turn }
		end)
	end
	function s.Jump(_: Script, toR: number, toD: number, y: number, seconds: number?): Script
		local a, length = now, seconds or 0.45
		return add(length, { R = toR, D = toD, Y = y, Turn = a.Turn }, function(t)
			local k = t / length
			return { R = a.R + (toR - a.R) * k, D = a.D + (toD - a.D) * k, Y = a.Y + (y - a.Y) * k + math.sin(math.pi * k) * 1.6, Turn = a.Turn }
		end)
	end
	s.At = function(t: number): Pose
		if t <= 0 or #steps == 0 then
			return first
		end
		for _, step in steps do
			if t < step.Till then
				return step.Play(t - step.From)
			end
		end
		return now
	end
	return s
end

local function play(id: string, script: Script): Actor
	return { Id = id, At = script.At }
end

-- Animals following a line drawn on the floor, each so many studs behind the leader.
-- along(t) = how far the leader has walked.
local function trail(points: { { number } }, along: (number) -> number): (number) -> Pose
	return function(t)
		local far = along(t)
		local speed = (along(t + 0.05) - along(t - 0.05)) / 0.1
		local left = far
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local dr, dd = b[1] - a[1], b[2] - a[2]
			local length = math.sqrt(dr * dr + dd * dd)
			if left <= length or i == #points - 1 then
				local k = left / length
				local turn = math.deg(math.atan2(dr, dd))
				local after = points[i + 2]
				local before = points[i - 1]
				-- Corners are rounded off over a couple of studs.
				if after and length - left < 1.2 then
					local on = math.deg(math.atan2(after[1] - b[1], after[2] - b[2]))
					turn = turned(turn, on, 0.5 - (length - left) / 2.4)
				elseif before and left < 1.2 then
					local was = math.deg(math.atan2(a[1] - before[1], a[2] - before[2]))
					turn = turned(was, turn, 0.5 + left / 2.4)
				end
				local hop = math.abs(math.sin(far * STRIDE)) * HOP * math.clamp(speed / 1.5, 0, 1)
				return { R = a[1] + dr * k, D = a[2] + dd * k, Y = hop, Turn = turn }
			end
			left -= length
		end
		return { R = 0, D = 0, Y = 0, Turn = 0 }
	end
end

local scenes: { Scene } = {}
local function scene(name: string, pen: string, seconds: number, from: View, to: View, actors: { Actor }): Scene
	local s: Scene = { Name = name, Pen = pen, Seconds = seconds, From = from, To = to, Actors = actors, Eyes = nil }
	table.insert(scenes, s)
	return s
end

-- 1. A swan and five ducklings in a line. The last one stops to look round, then rushes to catch up.
do
	local line = { { -16, -7.5 }, { 2.4, -7.5 }, { 2.4, -1 }, { -0.4, 6 } }
	local function walk(start: number): (number) -> number
		return function(t)
			return start + 2.5 * math.clamp(t, 0, 7)
		end
	end
	local actors = { { Id = "Swan", At = trail(line, walk(13.5)) } } :: { Actor }
	for i = 1, 4 do
		table.insert(actors, { Id = "PuddleDuckling", At = trail(line, walk(12.5 - 4.4 * i)) })
	end
	local late = trail(line, function(t)
		-- walks, stops for two seconds, then runs
		local walked = 2.5 * math.min(t, 1.6) + math.clamp(t - 3.8, 0, 2.55) * 6.8
		return -9 + math.min(walked, 2.5 * 7 + 0.2)
	end)
	table.insert(actors, { Id = "PuddleDuckling", At = function(t: number): Pose
		local p = late(t)
		if t > 1.7 and t < 3.7 then
			p.Turn += math.sin((t - 1.7) * math.pi) * 75 -- looks one way, then the other
		end
		return p
	end })
	scene("ducklings", "Pond", 9.5, view(0, 9.5, 19, 0, 1.4, -3.5, 46), view(0, 7.5, 16.5, 0, 1.6, -1.5, 46), actors)
end

-- 2. Penguins with their backs turned look round one by one, then all jump for joy.
do
	local actors = {} :: { Actor }
	for i, at in { { 0, 0.5 }, { -2.5, -4.6 }, { 2.5, -4.6 }, { 0, -9.4 } } do
		local s = begin(at[1], at[2], 180):Wait(0.7 + 0.75 * i):Face(0, 0.4):Till(4.6):Hop(4, 1.3, 0.45):Wait(0.5):Spin(0.7):Hop(2, 1.3, 0.45)
		table.insert(actors, play("Penguin", s))
	end
	scene("penguins", "Seashore", 9, view(0, 9.5, 20.5, 0, 2.2, -3, 46), view(0, 8.5, 18.5, 0, 2.6, -2.5, 46), actors)
end

-- 3. A capybara minds its own business while toads leap round and round it.
do
	local actors = { play("Capybara", begin(0, 0, 0)) } :: { Actor }
	for i = 0, 3 do
		table.insert(actors, { Id = "Toad", At = function(t: number): Pose
			local jumps = t / 0.62 + i * 0.25
			local n, k = math.floor(jumps), jumps % 1
			local go = math.rad((n + smooth(k)) * 24 + i * 90)
			local r, d = math.sin(go) * 5.1, math.cos(go) * 6.6
			return { R = r, D = d, Y = 4 * 1.5 * k * (1 - k), Turn = math.deg(math.atan2(math.cos(go) * 5.1, -math.sin(go) * 6.6)) }
		end })
	end
	scene("capybara_toads", "Swamp", 10, view(0, 15, 25, 0, 1.8, -0.5, 42), view(0, 12, 22.5, 0, 2, 0, 42), actors)
end

-- 4. A red panda plays peekaboo from behind the den, then comes to say hello.
scene("red_panda_peekaboo", "Bamboo", 10.5, view(-2.6, 11, 22.5, -7.4, 2.6, -4, 38), view(-1.6, 9.5, 20.5, -4.2, 2.5, -1, 38), {
	play("RedPanda", begin(-10, -6.4, 0)
		:Wait(1.0):Slide(-7.4, -6.4, 0.5):Wait(0.6):Slide(-10, -6.4, 0.3)
		:Wait(0.9):Slide(-6.2, -6.4, 0.6):Wait(1.0):Slide(-10, -6.4, 0.3)
		:Wait(0.7):Walk(-5, -6.4, 5):Walk(-3, 1.5, 5):Face(4, 0.3):Hop(2, 1, 0.4)),
})

-- 5. Eyes in a dark den... and out jumps a fox kit.
do
	local s = scene("den_eyes", "Woodland", 9, view(0.6, 6, 14.5, 0, 2.2, -5, 40), view(0.3, 5.8, 13.8, 0, 2.6, -3.5, 42), {
		play("FoxKit", begin(0, -6, 0):Wait(4.6):Jump(0, 0.6, 0, 0.55):Wait(0.5):Face(-28, 0.25):Wait(0.35):Face(28, 0.35):Wait(0.35):Face(0, 0.25):Hop(2, 0.9, 0.38)),
	})
	s.Eyes = { From = 0, Till = 4.6, Blinks = { 1.4, 2.7, 2.95 } }
end

-- 6. Two snow hares hop up nose to nose, then jump together.
do
	local function hare(side: number): Actor
		return play("SnowHare", begin(side * 9.5, -1, -side * 90):Walk(side * 2.6, -1, 3.2):Wait(0.9):Hop(1, 0.5, 0.3):Wait(0.6):Hop(3, 1.6, 0.5):Wait(0.3):Face(0, 0.4):Wait(0.4):Hop(2, 1, 0.4))
	end
	scene("nose_to_nose", "Mountain", 8.5, view(0, 9, 25, 0, 2.6, -1, 40), view(0, 7.5, 22.5, 0, 2.6, -1, 40), { hare(-1), hare(1) })
end

-- Dances ----------------------------------------------------------------------
-- Each move lasts one beat. h = hop, H = big hop, l / r = look left / right with a hop, b = turn
-- round, s = spin, - = rest. They start on the first frame, so any sound at that speed fits.
local function dance(r: number, d: number, bpm: number, moves: string): (number) -> Pose
	local beat = 60 / bpm
	-- How it faces at the start of each beat, worked out once.
	local facing = { 0 }
	for i = 1, #moves do
		local m = string.sub(moves, i, i)
		local now = facing[i]
		facing[i + 1] = if m == "l" then -45 elseif m == "r" then 45 elseif m == "b" then now + 180 elseif m == "s" then now + 360 elseif m == "h" or m == "-" then now else 0
	end
	return function(t)
		local n = math.clamp(math.floor(t / beat), 0, #moves - 1)
		local k = math.clamp(t / beat - n, 0, 1)
		local m = string.sub(moves, n + 1, n + 1)
		local a, b = facing[n + 1], facing[n + 2]
		local height = if m == "-" then 0 elseif m == "H" then 2.2 elseif m == "s" then 1.4 else 0.9
		-- In the air for most of the beat, and back down on it.
		local air = math.min(1, k / 0.8)
		return { R = r, D = d, Y = 4 * height * air * (1 - air), Turn = a + (b - a) * smooth(k / 0.6) }
	end
end

-- 7. Four frogs at 120 beats a minute, for 12 seconds.
scene("frog_dance_120bpm", "Garden", 12, view(0, 8.5, 18.5, 0, 1.6, -3, 44), view(0, 7, 15.5, 0, 1.8, -2.4, 44), {
	{ Id = "GardenFrog", At = dance(0, 1.5, 120, "h-h-lrlrhhHssbbH") },
	{ Id = "GardenFrog", At = dance(-2.9, -3.6, 120, "-h-hrlrlhhHssbbH") },
	{ Id = "GardenFrog", At = dance(2.9, -3.6, 120, "-h-hrlrlhhHssbbH") },
	{ Id = "GardenFrog", At = dance(0, -8.6, 120, "h-h-lrlrhhHssbbH") },
})
-- The same steps again for the second half.
for _, actor in scenes[#scenes].Actors do
	local once = actor.At
	actor.At = function(t: number): Pose
		return once(t % 8)
	end
end

-- 8. A giant panda and two red pandas at 100 beats a minute.
scene("panda_dance_100bpm", "Bamboo", 9.6, view(3, 10, 25, 3, 2.6, -2, 42), view(3, 8.5, 22, 3, 2.6, -2, 42), {
	{ Id = "GiantPanda", At = dance(3, -4.2, 100, "lrlrhhsHbbh-lrsH") },
	{ Id = "RedPanda", At = dance(0.1, 2.4, 100, "h-h-lrsHbbh-rlsH") },
	{ Id = "RedPanda", At = dance(5.9, 2.4, 100, "-h-hrlsHbbh-lrsH") },
})

-- 9. A T-Rex with two tiny backing dancers at 128 beats a minute.
scene("dino_dance_128bpm", "DinoValley", 7.5, view(0, 10.5, 26, 0, 3.4, -2, 44), view(0, 9, 23.5, 0, 3.4, -2, 44), {
	{ Id = "TRex", At = dance(0, -5, 128, "h-h-lrlrhhHsbbhH") },
	{ Id = "Compy", At = dance(-3, 5, 128, "-h-hrlrlhhHsbbhH") },
	{ Id = "Compy", At = dance(3, 5, 128, "-h-hrlrlhhHsbbhH") },
})

-- 10. Everybody run! ...then the reason walks in.
do
	local actors = {} :: { Actor }
	for i, at in { { -3.4, -4 }, { -0.8, -9 }, { 0.6, -1.5 }, { 3.6, -5 } } do
		table.insert(actors, play("Compy", begin(at[1], at[2], 0):Wait(0.5):Hop(1, 1, 0.3):Wait(0.05 * i):Walk(-6.6 + 2.65 * i, 7, 9):Face(180, 0.3):Till(4.6):Hop(1, 1.2, 0.35):Face(0, 0.2)))
	end
	table.insert(actors, play("TRex", begin(-13, -4, 90):Wait(2.6):Walk(0, -4, 3):Wait(0.2):Face(0, 0.6):Wait(0.6):Hop(1, 1, 0.5):Wait(0.8):Face(-35, 0.4):Wait(0.5):Face(0, 0.4)))
	scene("dino_run", "DinoValley", 12, view(0, 10, 25.5, 0, 3.4, -2, 44), view(0, 8.5, 23.5, 0, 3.6, -2, 44), actors)
end

-- 11. The tortoise and the roadrunner.
scene("tortoise_race", "Desert", 12.5, view(0, 9.5, 22, 0, 1.6, -2, 44), view(0, 8, 20, 0, 1.6, -0.5, 44), {
	play("Tortoise", begin(-2.6, -9, 0):Wait(0.8):Walk(-2.6, 6, 1.45)),
	play("Roadrunner", begin(2.6, -9, 0):Wait(0.8):Walk(2.6, -1.5, 9):Wait(0.6):Face(-120, 0.4):Wait(0.8):Face(150, 0.4):Wait(0.7):Spin(0.8, 2):Wait(1.2)
		:Face(-90, 0.4):Wait(0.8):Hop(1, 1.2, 0.35):Till(11):Walk(2.6, 3, 9)),
})

-- 12. Four chicks set off in a line, and one goes the wrong way.
do
	local actors = {} :: { Actor }
	for i, d in { 0, -4.4, -13.2 } do
		table.insert(actors, play("PeepTheChick", begin(0, math.max(d, -9.5), 0):Wait(if i == 3 then 1.8 else 0):Walk(0, 6 - (i - 1) * 4.4 - (if i == 3 then 4.4 else 0), if i == 3 then 1.5 else 1.3)))
	end
	table.insert(actors, play("PeepTheChick", begin(3.8, -4.4, 0):Wait(0.6):Walk(3.8, -9.5, 2.5):Wait(0.6):Face(130, 0.35):Wait(0.4):Face(-130, 0.4):Wait(0.4):Face(0, 0.25):Hop(1, 1.2, 0.35):Walk(3.8, 5.5, 7)))
	scene("wrong_way_chick", "Farm", 8.5, view(1.8, 10, 21.5, 1.8, 1.6, -2.5, 44), view(1.8, 9, 20, 1.8, 1.6, -1.5, 44), actors)
end

-- 13. Clownfish dart past, then a whale shark glides by.
do
	local actors = {} :: { Actor }
	for i, at in { { 0, -1, 1.2 }, { -5, 1, 0.4 }, { -9.5, -3.5, 1.6 }, { -10, 2.5, 1 } } do
		table.insert(actors, { Id = "Clownfish", Swims = true, At = function(t: number): Pose
			local x = -9 + at[1] * 0.4 + math.clamp(t - 0.3 * i, 0, 9) * 3.6
			return { R = math.clamp(x, -10, 10), D = at[2] * 0.8 + 4 + math.sin(t * 1.3 + i), Y = at[3] + math.sin(t * 2 + i) * 0.35, Turn = if x < 10 then 90 + math.sin(t * 1.3 + i) * 12 else 90 }
		end })
	end
	table.insert(actors, { Id = "WhaleShark", Swims = true, At = function(t: number): Pose
		return { R = 7.6 - 15.2 * smooth((t - 2.5) / 8.5), D = -4.5, Y = 0.8 + math.sin(t * 1.1) * 0.3, Turn = -90 + math.sin(t * 0.9) * 6 }
	end })
	scene("reef", "CoralReef", 11, view(0, 22, 19, 0, 2, -1, 42), view(0, 19, 17, 0, 2, -1, 42), actors)
end

-- 14. Cats love high places: a snow leopard hops up the blocks and shows off at the top.
scene("snow_leopard_climb", "MountainTop", 10, view(1, 8, 21, 0, 4, -4, 46), view(0, 9, 19, 0, 8.5, -5, 46), {
	play("SnowLeopard", begin(-6.5, 5.5, 60):Walk(0, 5.5, 3.2):Face(180, 0.4):Wait(0.3):Jump(0, 0, 5):Wait(0.6):Face(180, 0.2):Jump(0, -5, 10):Wait(0.5):Face(40, 0.6):Wait(0.6):Face(-35, 0.7):Wait(0.6):Face(0, 0.4)),
})

-- 15. A unicorn with mushroom sprites trotting behind it.
do
	local line = { { 13, -7 }, { -2.2, -7 }, { -2.2, -1 }, { 0.6, 6.5 } }
	local actors = {} :: { Actor }
	for i, id in { "Unicorn", "MushroomSprite", "MushroomSprite", "MushroomSprite" } do
		table.insert(actors, { Id = id, At = trail(line, function(t)
			return (if i == 1 then 9 else 6.5 - 3.6 * (i - 1)) + 2.5 * math.clamp(t, 0, 7)
		end) })
	end
	scene("unicorn_parade", "FairyGlade", 9, view(0, 11, 23, 0, 3, -3, 46), view(0, 9.5, 21, 0, 3.4, -1.5, 46), actors)
end

-- 16. Whatever the big mammoth does, the little one does too.
do
	local function moves(id: string, r: number, d: number, late: number): Actor
		return play(id, begin(r, d, 0):Wait(0.8 + late):Face(-70, 0.5):Wait(0.8):Face(70, 0.7):Wait(0.8):Face(0, 0.4):Wait(0.6):Hop(1, 1.2, 0.5):Wait(0.9):Spin(1):Wait(0.6):Hop(2, 1.2, 0.5))
	end
	scene("mammoth_copycat", "IceAge", 11.5, view(0, 10.5, 26, 0, 3.2, -1.5, 44), view(0, 9, 23.5, 0, 3.2, -1, 44), {
		moves("WoollyMammoth", -1.2, -6, 0), moves("MammothCalf", 1.4, 4, 0.55),
	})
end

-- 17. Kangaroo joeys bouncing past.
do
	local actors = {} :: { Actor }
	for i, d in { 3.2, -2.6, -8.4 } do
		table.insert(actors, { Id = "KangarooJoey", At = function(t: number): Pose
			local k = math.max(0, t - 0.35 * i) / 0.55
			local n = math.floor(k)
			local far = (n + smooth(k % 1)) * 1.7
			local lap = math.min(far, 17)
			local done = far >= 17
			local up = if done then 0 else 4 * 2 * (k % 1) * (1 - k % 1)
			return { R = (-8.5 + lap) * (if i == 2 then -1 else 1), D = d, Y = up, Turn = if i == 2 then -90 else 90 }
		end })
	end
	scene("joeys", "Outback", 7, view(0, 9.5, 25, 0, 2.8, -2.5, 44), view(0, 8.5, 23.5, 0, 2.8, -2.5, 44), actors)
end

-- 18. Slow stares, for reaction captions: an animal minding its business turns to look at you.
local function stare(name: string, pen: string, id: string, r: number, d: number, tall: number, from: number)
	scene(name, pen, 6.5, view(r, tall + 3, d + 21, r, tall * 0.6, d, 38), view(r, tall + 1.2, d + 15.5, r, tall * 0.62, d, 38), {
		play(id, begin(r, d, from):Wait(1.8):Face(0, 1.6):Wait(3.2)),
	})
end
stare("stare_capybara", "Swamp", "Capybara", 0, 0, 4.7, 90)
stare("stare_llama", "Mountain", "Llama", 0, 0, 8, -90)
stare("stare_shoebill", "Swamp", "Shoebill", 0, 0, 6.2, -90)
stare("stare_quokka", "Outback", "Quokka", 0, 0, 5, 120)
stare("stare_highland_cow", "Farm", "HighlandCow", 0, -1, 5.6, 90)

TikTokScenes.Scenes = scenes

-- Flights -----------------------------------------------------------------------

local function flight(name: string, seconds: number, from: View, to: View): Flight
	return { Name = name, Seconds = seconds, From = from, To = to }
end

TikTokScenes.Flights = {
	-- The low ones stay just above the visitors' heads.
	TikTok1 = {
		flight("blossom_avenue", 8, view(122, 13, -30, 84, 9, -30, 58), view(66, 11.5, -30, 28, 8, -30, 58)),
		flight("blossom_rise", 7, view(82.5, 23, -12, 82.5, 6, -36, 52), view(82.5, 44, 20, 82.5, 2, -35, 52)),
		flight("autumn_avenue", 8, view(-122, 13, -30, -84, 9, -30, 58), view(-66, 11.5, -30, -28, 8, -30, 58)),
		flight("autumn_rise", 7, view(-82.5, 23, -12, -82.5, 6, -36, 52), view(-82.5, 44, 20, -82.5, 2, -35, 52)),
		flight("water_garden", 8, view(0, 12, -60, 0, 8, -100, 58), view(0, 13, -104, 0, 7, -135, 55)),
		flight("water_garden_high", 7, view(0, 58, -52, 0, 0, -92, 46), view(0, 44, -66, 0, 0, -104, 46)),
		flight("zen_avenue", 8, view(-122, 13, -100, -84, 9, -100, 58), view(-66, 11.5, -100, -28, 8, -100, 58)),
		flight("zen_rise", 7, view(-82.5, 23, -82, -82.5, 6, -106, 52), view(-82.5, 44, -50, -82.5, 2, -105, 52)),
		flight("tropical_avenue", 8, view(122, 13, -100, 84, 9, -100, 58), view(66, 11.5, -100, 28, 8, -100, 58)),
		flight("tropical_rise", 7, view(82.5, 23, -82, 82.5, 6, -106, 52), view(82.5, 44, -50, 82.5, 2, -105, 52)),
		flight("whole_zoo", 8, view(0, 14, 34, 0, 5, -30, 58), view(0, 95, 70, 0, 0, -52, 58)),
	},
	TikTok2 = {
		flight("smiley_reveal", 8, view(82.5, 13, -72, 82.5, 5, -97, 55), view(82.5, 142, -96, 82.5, 5, -98, 56)),
		flight("heart_reveal", 8, view(-82.5, 13, -78, -82.5, 5, -97, 55), view(-82.5, 142, -98, -82.5, 5, -100, 56)),
		flight("bunny_army_low", 7, view(76, 16, -26, 82.5, 10, -47, 50), view(89, 16, -26, 82.5, 10, -47, 50)),
		flight("bunny_army_reveal", 8, view(82.5, 16, -30, 82.5, 9, -47, 50), view(82.5, 36, 0, 82.5, 4, -40, 55)),
		flight("bunny_army_watching", 7, view(82.5, 34, -74, 82.5, 2, -24, 55), view(82.5, 28, -66, 82.5, 2, -14, 50)),
		flight("lion_view", 7, view(82.5, 17, 13, 82.5, 6, -20, 52), view(82.5, 15, 7, 82.5, 7, -30, 52)),
		flight("toilet_street", 8, view(0, 12, -62, 0, 7, -92, 58), view(0, 12, -100, 0, 7, -130, 58)),
		flight("toilet_street_high", 6, view(0, 48, -60, 0, 0, -98, 50), view(0, 40, -72, 0, 0, -106, 50)),
		flight("hedge_maze_low", 7, view(-87.5, 17, 24, -86, 5, 5, 55), view(-83, 16, 0, -82.5, 5, -19, 55)),
		flight("hedge_maze_reveal", 8, view(-82.5, 20, 26, -82.5, 2, 0, 55), view(-82.5, 126, 4, -82.5, 2, 2, 56)),
		flight("candy_avenue", 8, view(-120, 10.5, -50, -90, 10, -50, 58), view(-82, 10.5, -50, -52, 10, -50, 58)),
		flight("frogs_garden", 5, view(-8, 13, -9, -24, 5, -12.5, 46), view(-9, 12, -16, -24, 5, -12.5, 46)),
		flight("frogs_jungle", 5, view(8, 13, -16, 24, 5, -12.5, 46), view(9, 12, -9, 24, 5, -12.5, 46)),
		flight("frogs_pond", 5, view(-8, 13, -44, -24, 5, -47.5, 46), view(-9, 12, -51, -24, 5, -47.5, 46)),
		flight("frogs_swamp", 5, view(8, 13, -51, 24, 5, -47.5, 46), view(9, 12, -44, 24, 5, -47.5, 46)),
	},
} :: { [string]: { Flight } }

-- Crates ------------------------------------------------------------------------

-- What each filmed crate holds, in order. Zone = the enclosure theme it's opened at.
-- Every one is a real result for that enclosure; which one comes out is chosen for the camera.
export type Drop = { Name: string, Theme: string, Ids: { string } }
TikTokScenes.Drops = {
	{ Name = "drop_unicorn", Theme = "FairyGlade", Ids = { "Unicorn" } },
	{ Name = "drop_dragon", Theme = "Volcano", Ids = { "Dragon" } },
	{ Name = "drop_t_rex", Theme = "DinoValley", Ids = { "TRex" } },
	{ Name = "drop_giant_panda", Theme = "BambooForest", Ids = { "GiantPanda" } },
	{ Name = "drop_axolotl", Theme = "Pond", Ids = { "Axolotl" } },
	{ Name = "drop_snow_leopard", Theme = "Mountain", Ids = { "SnowLeopard" } },
	{ Name = "drop_whale_shark", Theme = "CoralReef", Ids = { "WhaleShark" } },
	{ Name = "drop_cloud_whale", Theme = "SkyIslands", Ids = { "CloudWhale" } },
	{ Name = "drop_polar_bear", Theme = "Arctic", Ids = { "PolarBear" } },
	{ Name = "drop_woolly_mammoth", Theme = "IceAge", Ids = { "WoollyMammoth" } },
	-- "I kept rolling": two Commons, then the big one.
	{ Name = "drop_common_common_lion", Theme = "Savanna", Ids = { "Meerkat", "Warthog", "Lion" } },
	-- One of every rarity short of a full enclosure.
	{ Name = "drop_climbing_to_peacock", Theme = "Garden", Ids = { "Pottle", "GardenFrog", "PetalTailHummingbird", "Peacock" } },
} :: { Drop }

return TikTokScenes
