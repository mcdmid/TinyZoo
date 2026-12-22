--!strict
-- Shared look for the cosy UI: warm cream panels, chunky rounded buttons with a soft
-- "lip" underneath, tilted name tags and a squishy press bounce. Built for phones first:
-- buttons are big enough for a thumb, text stays readable, and key hints (E, R, Q...) only
-- show when the player is on a keyboard.

local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = {}

-- Fonts -----------------------------------------------------------------------
-- Fredoka One for titles and buttons, Nunito (extra bold) for smaller body text.
Theme.Font = Enum.Font.FredokaOne
Theme.TitleFace = Font.fromEnum(Enum.Font.FredokaOne)
Theme.BodyFace = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold)

-- Colours ---------------------------------------------------------------------
Theme.Panel = Color3.fromRGB(255, 250, 236) -- cream paper
Theme.PanelDeep = Color3.fromRGB(247, 237, 212) -- wells and inset areas
Theme.PanelStroke = Color3.fromRGB(226, 204, 166) -- soft biscuit edge
Theme.Card = Color3.fromRGB(255, 255, 255)
Theme.Text = Color3.fromRGB(110, 82, 60) -- warm cocoa
Theme.TextSoft = Color3.fromRGB(158, 128, 100)
Theme.Shadow = Color3.fromRGB(120, 86, 52)

Theme.Leaf = Color3.fromRGB(132, 206, 112) -- main "yes" colour
Theme.Sky = Color3.fromRGB(140, 206, 238)
Theme.Sun = Color3.fromRGB(255, 214, 92)
Theme.Peach = Color3.fromRGB(255, 166, 136) -- close / cancel
Theme.Berry = Color3.fromRGB(240, 130, 160)
Theme.Lilac = Color3.fromRGB(190, 160, 236)
Theme.PreviewSky = Color3.fromRGB(206, 234, 248)

-- Older names, still used around the code.
Theme.Accent = Theme.Leaf
Theme.Coin = Color3.fromRGB(255, 200, 64)
Theme.Dim = Color3.fromRGB(64, 44, 30)
Theme.ButtonGreen = Theme.Leaf
Theme.ButtonCream = Color3.fromRGB(255, 255, 255)
Theme.Silhouette = Color3.fromRGB(70, 52, 40)

-- Card colours for each rarity.
Theme.Rarity = {
	Common = Color3.fromRGB(198, 204, 186),
	Uncommon = Color3.fromRGB(140, 210, 120),
	Rare = Color3.fromRGB(120, 178, 245),
	Epic = Color3.fromRGB(196, 140, 236),
	Legendary = Color3.fromRGB(255, 198, 70),
} :: { [string]: Color3 }

-- Sizes -----------------------------------------------------------------------
Theme.TouchSize = 56 -- smallest button edge, in design pixels (Apple/Google ask for 44-48)
Theme.Corner = 18

-- Devices ---------------------------------------------------------------------

-- True when the player is mainly using a touch screen (phone or tablet).
function Theme.IsTouch(): boolean
	local ok, preferred = pcall(function()
		return UserInputService.PreferredInput
	end)
	if ok and preferred then
		return preferred == Enum.PreferredInput.Touch
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- True on a phone-sized touch screen (not a tablet).
function Theme.IsPhone(): boolean
	local view = Workspace.CurrentCamera.ViewportSize
	return Theme.IsTouch() and math.min(view.X, view.Y) < 500
end

-- True when key hints like "(R)" should show.
function Theme.ShowKeys(): boolean
	local ok, preferred = pcall(function()
		return UserInputService.PreferredInput
	end)
	if ok and preferred then
		return preferred == Enum.PreferredInput.KeyboardAndMouse
	end
	return UserInputService.KeyboardEnabled
end

-- Calls fn now and again whenever the player switches between touch, mouse and gamepad.
function Theme.OnInputChanged(fn: () -> ()): RBXScriptConnection?
	fn()
	local ok, signal = pcall(function()
		return UserInputService:GetPropertyChangedSignal("PreferredInput")
	end)
	if ok and signal then
		return signal:Connect(fn)
	end
	return UserInputService.LastInputTypeChanged:Connect(function()
		fn()
	end)
end

-- "Tap" on phones, "Click" with a mouse.
function Theme.Verb(): string
	return if Theme.IsTouch() then "Tap" else "Click"
end

-- Building blocks -------------------------------------------------------------

function Theme.Round(parent: GuiObject, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 14)
	corner.Parent = parent
end

function Theme.Stroke(parent: GuiObject, thickness: number?, color: Color3?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Theme.PanelStroke
	stroke.Thickness = thickness or 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

function Theme.Pad(parent: GuiObject, top: number, right: number?, bottom: number?, left: number?)
	local pad = parent:FindFirstChildOfClass("UIPadding") or Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingRight = UDim.new(0, right or top)
	pad.PaddingBottom = UDim.new(0, bottom or top)
	pad.PaddingLeft = UDim.new(0, left or right or top)
	pad.Parent = parent
end

-- Caps how big scaled text can get, so short words don't turn huge.
function Theme.MaxText(label: TextLabel | TextButton, max: number, min: number?)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = max
	limit.MinTextSize = min or 1
	limit.Parent = label
end

-- A soft two-tone fill: lighter at the top, a touch darker at the bottom.
function Theme.SoftFill(parent: GuiObject, darken: number?)
	local d = 1 - (darken or 0.05)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(d, d, d))
	gradient.Parent = parent
end

-- Title text (Fredoka), scaled to fit its box.
function Theme.Label(parent: Instance, text: string, size: UDim2, position: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Font = Theme.Font
	label.TextColor3 = Theme.Text
	label.TextScaled = true
	label.Text = text
	label.Parent = parent
	return label
end

-- Smaller body text (Nunito) at a fixed size, wrapping onto more lines if needed.
function Theme.Body(parent: Instance, text: string, textSize: number, size: UDim2, position: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.FontFace = Theme.BodyFace
	label.TextColor3 = Theme.TextSoft
	label.TextSize = textSize
	label.TextWrapped = true
	label.Text = text
	label.Parent = parent
	return label
end

-- Squish on press, bounce back on release. Works for mouse and touch.
function Theme.Squish(button: GuiButton)
	local scale = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = button
	local down = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local up = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			TweenService:Create(scale, down, { Scale = 0.92 }):Play()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			TweenService:Create(scale, up, { Scale = 1 }):Play()
		end
	end)
	button.MouseEnter:Connect(function()
		if not Theme.IsTouch() then
			TweenService:Create(scale, up, { Scale = 1.04 }):Play()
		end
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, up, { Scale = 1 }):Play()
	end)
end

-- A chunky pill button. The darker strip along the bottom (the "lip") follows whatever
-- BackgroundColor3 the button has, so recolouring a button later keeps the look.
function Theme.Button(parent: Instance, text: string, color: Color3, size: UDim2, position: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.BackgroundColor3 = color
	button.Size = size
	button.Position = position
	button.Font = Theme.Font
	button.TextColor3 = Theme.Text
	button.TextScaled = true
	button.Text = text
	button.Parent = parent
	Theme.Round(button, 999)
	Theme.Stroke(button, 2.5)
	local lip = Instance.new("UIGradient")
	lip.Rotation = 90
	lip.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.8, Color3.new(0.97, 0.97, 0.97)),
		ColorSequenceKeypoint.new(0.81, Color3.new(0.84, 0.84, 0.84)),
		ColorSequenceKeypoint.new(1, Color3.new(0.84, 0.84, 0.84)),
	})
	lip.Parent = button
	Theme.Pad(button, 9, 16, 15, 16)
	Theme.MaxText(button, 30)
	Theme.Squish(button)
	return button
end

-- A little gold coin, drawn (no emoji, so it looks the same on every device): a sunny disc
-- with a white rim, an inner ring like the HUD's coin badge, and a soft shine.
function Theme.CoinIcon(parent: Instance, size: number): Frame
	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.Size = UDim2.fromOffset(size, size)
	coin.BackgroundColor3 = Theme.Coin
	coin.Parent = parent
	Theme.Round(coin, 999)
	Theme.Stroke(coin, math.max(1.5, size / 14), Color3.new(1, 1, 1))
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.62, 0.62)
	ring.BackgroundTransparency = 1
	ring.Parent = coin
	Theme.Round(ring, 999)
	Theme.Stroke(ring, math.max(1, size / 16), Theme.Coin:Lerp(Theme.Shadow, 0.25))
	local shine = Instance.new("Frame")
	shine.Position = UDim2.fromScale(0.24, 0.2)
	shine.Size = UDim2.fromScale(0.18, 0.18)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.25
	shine.Parent = coin
	Theme.Round(shine, 999)
	return coin
end

-- A soft, chubby star, drawn (no font glyph): five rounded rays round a round middle, with a
-- darker copy a little below it as its shadow lip, like the buttons. Lit stars are sunny gold,
-- unlit ones a pale biscuit. Returns the star; call Theme.SetStar to light it.
local STAR_LIT, STAR_LIT_LIP = Color3.fromRGB(255, 206, 84), Color3.fromRGB(222, 160, 60)
local STAR_DIM, STAR_DIM_LIP = Color3.fromRGB(247, 232, 204), Color3.fromRGB(218, 196, 160)

local function starShape(parent: Instance, size: number, name: string, y: number): Frame
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Position = UDim2.fromOffset(0, y)
	holder.Parent = parent
	local middle = Instance.new("Frame")
	middle.Name = "Part"
	middle.AnchorPoint = Vector2.new(0.5, 0.5)
	middle.Position = UDim2.fromScale(0.5, 0.54)
	middle.Size = UDim2.fromOffset(size * 0.46, size * 0.46)
	middle.BorderSizePixel = 0
	middle.Parent = holder
	Theme.Round(middle, 999)
	for i = 0, 4 do
		local angle = math.rad(i * 72)
		local ray = Instance.new("Frame")
		ray.Name = "Part"
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Size = UDim2.fromOffset(size * 0.3, size * 0.5)
		ray.Position = UDim2.new(0.5, math.sin(angle) * size * 0.22, 0.54, -math.cos(angle) * size * 0.22)
		ray.Rotation = i * 72
		ray.BorderSizePixel = 0
		ray.Parent = holder
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = ray
	end
	return holder
end

local function paint(holder: Instance, color: Color3)
	for _, part in holder:GetChildren() do
		if part:IsA("Frame") then
			part.BackgroundColor3 = color
		end
	end
end

function Theme.SetStar(star: Frame, lit: boolean)
	paint(star:FindFirstChild("Lip") :: Frame, if lit then STAR_LIT_LIP else STAR_DIM_LIP)
	paint(star:FindFirstChild("Face") :: Frame, if lit then STAR_LIT else STAR_DIM)
	star:SetAttribute("Lit", lit)
end

function Theme.Star(parent: Instance, size: number, lit: boolean?): Frame
	local star = Instance.new("Frame")
	star.Name = "Star"
	star.BackgroundTransparency = 1
	star.Size = UDim2.fromOffset(size, size)
	star.Parent = parent
	starShape(star, size, "Lip", math.max(2, size / 12))
	starShape(star, size, "Face", 0)
	Theme.SetStar(star, lit == true)
	return star
end

-- A row of stars (e.g. luck level 2 of 5). Returns the row and a function to set how many are lit;
-- a newly lit star gives a little bounce.
function Theme.Stars(parent: Instance, size: number, count: number): (Frame, (number) -> ())
	local row = Instance.new("Frame")
	row.Name = "Stars"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(count * size + (count - 1) * 4, size + 4)
	row.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	local stars = {}
	for i = 1, count do
		local star = Theme.Star(row, size, false)
		star.LayoutOrder = i
		stars[i] = star
	end
	local first = true
	local function set(level: number)
		for i, star in stars do
			local lit = i <= level
			local was = star:GetAttribute("Lit")
			Theme.SetStar(star, lit)
			if lit and not was and not first then
				local scale = Instance.new("UIScale")
				scale.Scale = 1.5
				scale.Parent = star
				local tween = TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
				tween.Completed:Once(function()
					scale:Destroy()
				end)
				tween:Play()
			end
		end
		first = false
	end
	return row, set
end

-- Puts "text" and a coin icon (centred, side by side) on a button, e.g. "Release for 15 (coin)".
-- noCoin leaves the coin off. Call again to change the text.
function Theme.CoinText(button: TextButton, text: string, noCoin: boolean?)
	button.Text = ""
	local row = button:FindFirstChild("CoinText") :: Frame?
	if not row then
		local r = Instance.new("Frame")
		r.Name = "CoinText"
		r.BackgroundTransparency = 1
		r.Size = UDim2.fromScale(1, 1)
		r.Parent = button
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.Padding = UDim.new(0, 8)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = r
		local label = Instance.new("TextLabel")
		label.Name = "Text"
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromScale(0, 1)
		label.Font = Theme.Font
		label.TextColor3 = Theme.Text
		label.TextSize = 26
		label.LayoutOrder = 1
		label.Parent = r
		local coin = Theme.CoinIcon(r, 26)
		coin.LayoutOrder = 2
		row = r
	end
	local r = row :: Frame
	local label = r:FindFirstChild("Text") :: TextLabel
	label.Text = text
	-- Shrink long text to fit the button (less the padding and the coin).
	local width = if button.Size.X.Scale == 0 and button.Size.X.Offset > 0 then button.Size.X.Offset elseif button.AbsoluteSize.X > 0 then button.AbsoluteSize.X else 200
	local room = width - 32 - (if noCoin then 0 else 34)
	local size = 26
	while size > 14 and TextService:GetTextSize(text, size, Theme.Font, Vector2.new(10000, 100)).X > room do
		size -= 1
	end
	label.TextSize = size
	local coin = r:FindFirstChild("Coin") :: Frame
	coin.Visible = not noCoin
end

-- A chunky drawn cross (or plus) in the middle of a button. Symbols like "✕", "✚" and "▼" come
-- out blank on some devices, so anything that isn't an emoji is drawn.
function Theme.Cross(parent: Instance, size: number, color: Color3, plus: boolean?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Cross"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.new(0.5, 0, 0.5, -2)
	holder.Size = UDim2.fromOffset(size, size)
	holder.Rotation = if plus then 0 else 45
	holder.Parent = parent
	for _, angle in { 0, 90 } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Size = UDim2.new(1, 0, 0, math.floor(size * 0.27))
		bar.Rotation = angle
		bar.BackgroundColor3 = color
		bar.Parent = holder
		Theme.Round(bar, 999)
	end
	return holder
end

-- A drawn arrow pointing down ("there's more").
function Theme.DownArrow(parent: Instance, size: number, color: Color3): Frame
	local holder = Instance.new("Frame")
	holder.Name = "DownArrow"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(size, size)
	holder.Parent = parent
	for _, side in { -1, 1 } do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5 + side * 0.2, 0.5)
		bar.Size = UDim2.fromScale(0.68, 0.24)
		bar.Rotation = -side * 45
		bar.BackgroundColor3 = color
		bar.Parent = holder
		Theme.Round(bar, 999)
	end
	return holder
end

-- A round peach button with a drawn cross (Animal Crossing style), for closing panels.
-- The cross is two rounded bars, so it doesn't depend on a font having a "✕".
function Theme.CloseButton(parent: Instance, position: UDim2): TextButton
	local button = Theme.Button(parent, "", Theme.Peach, UDim2.fromOffset(Theme.TouchSize, Theme.TouchSize), position)
	button.Name = "Close"
	Theme.Cross(button, 26, Color3.new(1, 1, 1))
	return button
end

-- A round button with a symbol, and a little caption underneath (outside the circle).
function Theme.IconButton(parent: Instance, icon: string, caption: string?, color: Color3, diameter: number, position: UDim2?): TextButton
	local button = Theme.Button(parent, icon, color, UDim2.fromOffset(diameter, diameter), position or UDim2.new())
	button.Name = caption or icon
	-- The room round the icon goes with the button's size, so small ones keep a readable icon.
	local pad = button:FindFirstChildOfClass("UIPadding") :: UIPadding
	pad.PaddingTop = UDim.new(0.15, 0)
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0.2, 0), UDim.new(0.2, 0)
	pad.PaddingBottom = UDim.new(0.25, 0)
	if caption then
		local label = Instance.new("TextLabel")
		label.Name = "Caption"
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, 1 + 0.25 / 0.6, 5) -- just under the button (positions count from inside the padding)
		label.Size = UDim2.fromOffset(diameter + 40, 20)
		label.Font = Theme.Font
		label.TextSize = 17
		label.TextColor3 = Theme.Text
		label.Text = caption
		label.Parent = button
		-- A cream edge, so it reads over grass, paths and buildings alike.
		local edge = Instance.new("UIStroke")
		edge.Color = Theme.Panel
		edge.Thickness = 3
		edge.Parent = label
	end
	return button
end

-- A tilted name tag that sits on a panel's top-left edge, like a label stuck on a box.
function Theme.TitleTag(parent: GuiObject, text: string, color: Color3?): TextLabel
	local tag = Instance.new("TextLabel")
	tag.Name = "TitleTag"
	tag.AnchorPoint = Vector2.new(0, 0.5)
	tag.Position = UDim2.fromOffset(22, 0)
	tag.Size = UDim2.fromOffset(0, 46)
	tag.AutomaticSize = Enum.AutomaticSize.X
	tag.Rotation = -3
	tag.BackgroundColor3 = color or Theme.Sun
	tag.Font = Theme.Font
	tag.TextSize = 28
	tag.TextColor3 = Theme.Text
	tag.Text = text
	tag.ZIndex = 5
	tag.Parent = parent
	Theme.Round(tag, 999)
	Theme.Stroke(tag, 3, Color3.new(1, 1, 1))
	Theme.Pad(tag, 0, 22, 0, 22)
	return tag
end

-- A small rounded label with a coloured background (odds, prices, tags).
function Theme.Chip(parent: Instance, text: string, color: Color3, textSize: number?): TextLabel
	local chip = Instance.new("TextLabel")
	chip.BackgroundColor3 = color
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Size = UDim2.fromOffset(0, (textSize or 16) + 14)
	chip.FontFace = Theme.BodyFace
	chip.TextSize = textSize or 16
	chip.TextColor3 = Theme.Text
	chip.Text = text
	chip.Parent = parent
	Theme.Round(chip, 999)
	Theme.Pad(chip, 0, 12, 0, 12)
	return chip
end

-- A white card with a soft edge, for items in a menu.
function Theme.CardFrame(parent: Instance, className: string?): GuiObject
	local card = Instance.new((className or "Frame") :: any) :: GuiObject
	card.BackgroundColor3 = Theme.Card
	card.Parent = parent
	Theme.Round(card, 18)
	Theme.Stroke(card, 3)
	if card:IsA("TextButton") then
		(card :: TextButton).Text = ""
		;(card :: TextButton).AutoButtonColor = false
		Theme.Squish(card :: TextButton)
	end
	return card
end

-- A sky-blue window for a 3D preview inside a card.
function Theme.PreviewWell(parent: Instance, size: UDim2, position: UDim2): Frame
	local well = Instance.new("Frame")
	well.BackgroundColor3 = Theme.PreviewSky
	well.Size = size
	well.Position = position
	well.ClipsDescendants = true
	well.Parent = parent
	Theme.Round(well, 14)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(236, 230, 205))
	gradient.Parent = well
	return well
end

return Theme
