--!strict
-- Turns raw finger touches into what the player meant while building on a phone or tablet:
--   * a tap
--   * a one-finger drag (what it does depends on where it started, see Pick)
--   * two fingers: slide to move the view, pinch to zoom, twist to turn
-- A second finger landing cancels a one-finger drag, so starting a pinch never lays a path.
-- No Roblox services in here: BuildCamera feeds it, which also makes it easy to test.
-- (Roblox's own TouchPinch event is avoided on purpose: it has stopped scripted cameras
-- working on some phones, devforum 4079118.)

local TouchGestures = {}

export type Handler = {
	Pick: (pos: Vector2) -> string, -- names the drag that would start here
	Tap: (pos: Vector2) -> (),
	DragStart: (kind: string, pos: Vector2) -> (),
	DragMove: (kind: string, pos: Vector2) -> (),
	DragEnd: (kind: string, pos: Vector2) -> (),
	DragCancel: (kind: string) -> (),
	-- The view follows two fingers: their middle moved, they spread by scale, they turned by
	-- twist (radians, clockwise on the screen).
	View: (from: Vector2, to: Vector2, scale: number, twist: number) -> (),
}

export type Recogniser = {
	Began: (id: any, pos: Vector2) -> (),
	Moved: (id: any, pos: Vector2) -> (),
	Ended: (id: any, pos: Vector2) -> (),
	Reset: () -> (),
	-- The one-finger drag going on now, and where the finger is.
	Dragging: () -> (string?, Vector2?),
}

local SLOP = 9 -- a finger can wobble this many pixels and still be a tap

function TouchGestures.New(handler: Handler): Recogniser
	local fingers: { [any]: Vector2 } = {}
	local order: { any } = {}
	-- Idle, Pending (one finger down, not moved yet), Drag, Two, Spent (waiting for all fingers up)
	local mode = "Idle"
	local kind = ""
	local start = Vector2.zero
	local last = Vector2.zero

	local function pair(): (Vector2, Vector2)
		return fingers[order[1]], fingers[order[2]]
	end

	local self = {} :: Recogniser

	function self.Began(id: any, pos: Vector2)
		if fingers[id] then
			return
		end
		fingers[id] = pos
		table.insert(order, id)
		if #order == 1 then
			mode, start, last = "Pending", pos, pos
			kind = handler.Pick(pos)
		elseif #order == 2 then
			if mode == "Drag" then
				handler.DragCancel(kind)
			end
			mode = "Two"
		end
	end

	function self.Moved(id: any, pos: Vector2)
		if not fingers[id] then
			return
		end
		if mode == "Two" and (id == order[1] or id == order[2]) then
			local a, b = pair()
			fingers[id] = pos
			local c, d = pair()
			local before, after = b - a, d - c
			local scale, twist = 1, 0
			if before.Magnitude > 20 and after.Magnitude > 20 then
				scale = after.Magnitude / before.Magnitude
				twist = math.atan2(before.X * after.Y - before.Y * after.X, before.X * after.X + before.Y * after.Y)
			end
			handler.View((a + b) / 2, (c + d) / 2, scale, twist)
			return
		end
		fingers[id] = pos
		if id ~= order[1] then
			return
		end
		if mode == "Pending" and (pos - start).Magnitude > SLOP then
			mode = "Drag"
			handler.DragStart(kind, start)
		end
		if mode == "Drag" then
			last = pos
			handler.DragMove(kind, pos)
		end
	end

	function self.Ended(id: any, pos: Vector2)
		if not fingers[id] then
			return
		end
		local first = id == order[1]
		fingers[id] = nil
		table.remove(order, table.find(order, id) :: number)
		if mode == "Pending" and first then
			mode = "Spent"
			handler.Tap(pos)
		elseif mode == "Drag" and first then
			mode = "Spent"
			handler.DragEnd(kind, pos)
		elseif mode == "Two" and #order < 2 then
			-- The finger left behind doesn't tap or drag by accident.
			mode = "Spent"
		end
		if #order == 0 then
			mode = "Idle"
		end
	end

	function self.Reset()
		if mode == "Drag" then
			handler.DragCancel(kind)
		end
		table.clear(fingers)
		table.clear(order)
		mode = "Idle"
	end

	function self.Dragging(): (string?, Vector2?)
		if mode == "Drag" then
			return kind, last
		end
		return nil, nil
	end

	return self
end

return TouchGestures
