--!strict
-- Endless sea (Cam, 18 Dec: "look at the background, can we have a nicer solution?").
-- The server's sea stops a couple of thousand studs out, and past it zoomed-out cameras saw
-- a grey void. This keeps a 5 x 5 grid of big flat sea slabs under the camera, a little lower
-- than the server's sea (so the shallows and beaches still show on top), out to the horizon.
-- Client only: nothing to collide with, no shadows, a few parts.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Horizon = {}

local SLAB = 2048 -- the biggest a part can be
local GRID = 2 -- slabs each side of the middle one
local TOP = 3.0 -- top of this sea (the zoo's sea is at 3.7, Zoo Island's at 3.8)

function Horizon.Start(hub: boolean)
	local colour = if hub then Color3.fromRGB(80, 170, 220) else Color3.fromRGB(110, 200, 235)
	local folder = Instance.new("Folder")
	folder.Name = "Horizon"
	local slabs: { { part: BasePart, i: number, j: number } } = {}
	for i = -GRID, GRID do
		for j = -GRID, GRID do
			local p = Instance.new("Part")
			p.Name = "Sea"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = colour
			p.Size = Vector3.new(SLAB, 1, SLAB)
			p.Parent = folder
			table.insert(slabs, { part = p, i = i, j = j })
		end
	end
	folder.Parent = Workspace
	local cx, cz = math.huge, math.huge
	local function follow()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local at = camera.CFrame.Position
		local nx, nz = math.floor(at.X / SLAB + 0.5), math.floor(at.Z / SLAB + 0.5)
		if nx == cx and nz == cz then
			return
		end
		cx, cz = nx, nz
		for _, s in slabs do
			s.part.CFrame = CFrame.new((cx + s.i) * SLAB, TOP - 0.5, (cz + s.j) * SLAB)
		end
	end
	follow()
	local last = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - last > 0.5 then
			last = now
			follow()
		end
	end)
end

return Horizon
