--!strict
-- Building with touch (Cam, 22 Dec): what you're building stays in front of you, and you put it
-- where you want by walking and turning the camera as normal. This keeps the character facing
-- the way the camera looks, lifts the camera a little so the character doesn't hide the item,
-- and says where "in front" is. Tilting the camera up reaches further, tilting it down brings
-- the item closer. With a mouse nothing here is used: the item follows the pointer.
-- ZooPlacer and DecorPlacer use it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local BuildAhead = {}

export type Session = {
	-- The point in front of the character, from near to near + reach studs away (nil while
	-- there's no character).
	At: (near: number, reach: number) -> Vector3?,
	Stop: () -> (),
}

local HIGH, LOW = math.rad(45), math.rad(10) -- looking down this much is nearest, this little is furthest
local TURN_SPEED = 16
local TAP_TIME, TAP_SLOP = 0.35, 12

local function body(): (Humanoid?, BasePart?)
	local character = Players.LocalPlayer.Character
	if not character then
		return nil, nil
	end
	return character:FindFirstChildOfClass("Humanoid"), character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Where a ray meets the ground (nil when it points at the sky).
function BuildAhead.Hit(ray: Ray, ground: number): Vector3?
	if ray.Direction.Y >= -0.01 then
		return nil
	end
	return ray.Origin + ray.Direction * ((ground - ray.Origin.Y) / ray.Direction.Y)
end

-- onTap: a quick tap on the world (not a button, and not the start of a camera drag).
function BuildAhead.Begin(onTap: (pos: Vector2) -> ()): Session
	local player = Players.LocalPlayer
	local turning: Humanoid? = nil -- whose turning we've taken over
	local lift = 0
	local wantLift = 3

	player:SetAttribute("TouchBuilding", true)

	local function release()
		local humanoid = turning
		if humanoid then
			humanoid.AutoRotate = true
			humanoid.CameraOffset = Vector3.zero
		end
		turning = nil
	end

	-- Touch positions leave out the top bar; the camera's screen points count it.
	local function screen(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y + GuiService:GetGuiInset().Y)
	end
	local taps: { [InputObject]: { At: Vector2, Clock: number } } = {}

	local conns: { RBXScriptConnection } = {}
	table.insert(conns, UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.Touch then
			taps[input] = { At = screen(input), Clock = os.clock() }
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		local began = taps[input]
		taps[input] = nil
		if began and os.clock() - began.Clock < TAP_TIME and (screen(input) - began.At).Magnitude < TAP_SLOP then
			onTap(began.At)
		end
	end))
	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		local humanoid, root = body()
		if humanoid ~= turning then
			release() -- a new character
			lift = 0
		end
		if not humanoid or not root then
			return
		end
		turning = humanoid
		humanoid.AutoRotate = false
		lift += (wantLift - lift) * math.min(1, dt * 8)
		humanoid.CameraOffset = Vector3.new(0, lift, 0)
		if humanoid.Sit or root.Anchored then
			return
		end
		local look = Workspace.CurrentCamera.CFrame.LookVector
		local facing = root.CFrame.LookVector
		local by = math.atan2(-look.X, -look.Z) - math.atan2(-facing.X, -facing.Z)
		by = (by + math.pi) % (2 * math.pi) - math.pi -- the short way round
		if math.abs(by) > 0.005 then
			root.CFrame *= CFrame.Angles(0, by * math.min(1, dt * TURN_SPEED), 0)
		end
	end))

	local stopped = false
	return {
		At = function(near, reach)
			local _, root = body()
			if not root then
				return nil
			end
			wantLift = 3 + near * 0.15 -- big things need a higher look
			local look = Workspace.CurrentCamera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.01 then
				flat = root.CFrame.LookVector -- looking straight down
			end
			local down = -math.asin(math.clamp(look.Y, -1, 1))
			local far = math.clamp((HIGH - down) / (HIGH - LOW), 0, 1)
			return root.Position + flat.Unit * (near + reach * far)
		end,
		Stop = function()
			if stopped then
				return
			end
			stopped = true
			for _, c in conns do
				c:Disconnect()
			end
			release()
			player:SetAttribute("TouchBuilding", false)
		end,
	}
end

return BuildAhead
