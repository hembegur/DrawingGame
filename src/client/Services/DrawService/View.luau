--!nonstrict
-- The UI lives in Studio, outside the Rojo tree.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local View = {}
View.__index = View

export type Mode = "Draw" | "Grip" | "Preview" | "Hold"
local off = UDim2.fromOffset
local panelHeights = { Colors = 498, Preferences = 310, Reference = 390 }

-- Public bindings for DrawService. The two container trees are authored in Studio.
export type View = {
	Screen: ScreenGui,
	Root: Frame,
	Canvas: ImageLabel,
	Body: ScrollingFrame,
	Inks: { Color3 },
	Create: TextButton,
	Hold: TextButton,
	Back: TextButton,
	Proceed: TextButton,
	Reopen: TextButton,
	Notice: TextLabel,
	Length: TextButton,
	Rotate: TextButton,
	Sideways: TextButton,
	Marker: Frame,
	Edges: { TextButton },
	Show: (View, Mode, boolean) -> (),
	Edge: (View, Color3?) -> (),
	Rotation: (View, number, number) -> (),
}

-- Reuse Sketchbook's brush slider styling when opening an older copy of the UI.
local function setupRotation(cutout, body)
	local length = cutout:WaitForChild("Size")
	length.Position, length.Size = off(162, 10), off(92, 34)
	cutout.Edge.Size = off(144, 26)
	for i, name in { "Rotate", "Sideways" } do
		local control = cutout:FindFirstChild(name) or body.AlphaSlider:Clone()
		control.Name = name
		control.Text = ""
		control.BackgroundTransparency = 1
		control.AutoButtonColor = false
		control.Position, control.Size = off(22, 90 + (i - 1) * 56), off(224, 56)
		local track = control:FindFirstChild("Track") or body.AlphaSlider.Track:Clone()
		track.Size = UDim2.new(1, 0, 0, 6)
		track.Position = off(0, 37)
		track.Parent = control
		local caption = control:FindFirstChild("Caption") or body.Opacity:Clone()
		caption.Name = "Caption"
		caption.Text = if i == 1 then "Turn" else "Side"
		caption.Position = off(-6, 0)
		caption.Parent = control
		local value = control:FindFirstChild("Value") or body.Percent:Clone()
		value.Name = "Value"
		value.Position = UDim2.new(1, -58, 0, 0)
		value.Parent = control
		control.Parent = cutout
	end
end

local function setupLayers(panel, body)
	body.Layers.Visible = false
	body.Settings.Position, body.Settings.Size = off(16, 568), off(236, 39)
	body.Settings.Icon.Position = off(70, 9)
	panel.Close.Visible = false
	panel.Heading.Text = "LAYERS"
	panel.Heading.TextSize = body.Heading.TextSize
	panel.Heading.TextColor3 = body.Heading.TextColor3
	panel.Heading.Position, panel.Heading.Size = off(16, 10), off(72, 36)
	local page = panel.Page
	page.Position, page.Size = off(0, 0), UDim2.fromScale(1, 1)
	page.CanvasSize = off(0, 0)
	page.ScrollingEnabled = false
	page.Add.Text = "+ Add"
	page.Add.Position, page.Add.Size = off(92, 10), off(76, 36)
	page.DeleteLayer.Text = "Delete"
	page.DeleteLayer.Position, page.DeleteLayer.Size = off(176, 10), off(76, 36)
	page.Rows.Position = off(10, 56)
	page.Rows.Size = UDim2.new(1, -20, 1, -64)
	page.Rows.ScrollingDirection = Enum.ScrollingDirection.Y
end

function View.slider(control, t)
	control.Track.Progress.Size = UDim2.fromScale(t, 1)
	control.Track.Thumb.Position = UDim2.fromScale(t, 0.5)
end

function View:Rotation(turn, side)
	self.Rotate.Value.Text = turn .. "°"
	self.Sideways.Value.Text = side .. "°"
	View.slider(self.Rotate, turn / 360)
	View.slider(self.Sideways, side / 360)
end

function View.new(): View
	local screen = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("Sketchbook")
	local root = screen:WaitForChild("Workspace") :: Frame
	local header = root:WaitForChild("Header")
	local canvas = root:WaitForChild("Stage").PaperArea.Paper
	local body = root:WaitForChild("Tools").Body
	local cutout = root.Cutout
	if not cutout.Rotate:FindFirstChild("Track") then
		setupRotation(cutout, body)
	end
	if body.Layers.Visible or root.LayerPanel.Close.Visible then
		setupLayers(root.LayerPanel, body)
	end
	local inks, edges = {}, {}
	for i = 1, 8 do
		inks[i] = body.Palette["Ink" .. i].Dot.BackgroundColor3
		edges[i] = cutout.Swatches["Ink" .. i]
		edges[i].Dot.BackgroundColor3 = inks[i]
	end
	local self = setmetatable({
		Screen = screen,
		Root = root,
		Canvas = canvas,
		Body = body,
		Inks = inks,
		Edges = edges,
		Create = header["Create Tool"],
		Hold = header.Hold,
		Back = header.Back,
		Proceed = header.Preview,
		Reopen = screen.Reopen,
		Notice = screen.Notice,
		Length = cutout:WaitForChild("Size"),
		Rotate = cutout.Rotate,
		Sideways = cutout.Sideways,
		Marker = canvas.Grip,
		Mode = "Draw",
		Left = false,
		Focus = false,
		Zoom = 1,
		Offset = Vector2.zero,
		Panel = nil,
	}, View)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if root.Parent then
			self:Layout()
		end
	end)
	self:Show("Draw", false)
	return self
end

function View:PositionPaper()
	local stage = self.Root.Stage
	local size = stage.AbsoluteSize
	local width = math.max(4, math.min(size.X - 16, (size.Y - 18) * 4 / 3)) * self.Zoom
	local height = width * 3 / 4
	-- Keep enough of the sheet visible to drag it back.
	local limitX = math.max(0, (size.X + width) / 2 - 54)
	local limitY = math.max(0, (size.Y + height) / 2 - 54)
	local pan = Vector2.new(math.clamp(self.Offset.X, -limitX, limitX), math.clamp(self.Offset.Y, -limitY, limitY))
	self.Offset = pan
	stage.PaperArea.Size = off(width, height)
	stage.PaperArea.Position = UDim2.new(0.5, pan.X, 0.5, pan.Y)
	self.Root.Footer.Zoom.Reset.Text = math.round(self.Zoom * 100) .. "%"
end

function View:Magnify(factor, point)
	if factor == 0 then
		self.Zoom, self.Offset = 1, Vector2.zero
	else
		local stage = self.Root.Stage
		local center = stage.AbsolutePosition + stage.AbsoluteSize / 2
		local pivot = if point then point - center else Vector2.zero
		local nextZoom = math.clamp(self.Zoom * factor, 0.5, 8)
		self.Offset = pivot + (self.Offset - pivot) * (nextZoom / self.Zoom)
		self.Zoom = nextZoom
	end
	self:PositionPaper()
end

local function layoutHeader(self, width, height)
	local header = self.Root.Header
	local draw = self.Mode == "Draw"
	local small = width < 720
	local tiny = width < 490
	local gap = if tiny then 4 else 8
	local right = width - gap
	local function place(button, w)
		if not button.Visible then
			return
		end
		right -= w
		button.Size = off(w, 38)
		button.Position = off(right, (height - 38) / 2)
		right -= gap
	end
	if draw then
		self.Create.Text = if small then "Create" else "Create Tool"
		place(self.Create, if tiny then 62 elseif small then 82 else 122)
		place(self.Hold, if tiny then 46 else 64)
		place(header.Focus, 40)
		place(header.Clear, if tiny then 52 else 70)
		for _, name in { "Redo", "Undo" } do
			local t = header[name]
			t.Text = if small then "" else "      " .. name
			t.Icon.Position = off(if small then 9 else 8, 8)
			place(t, if small then 40 else 84)
		end
	else
		place(self.Proceed, if tiny then 76 else 106)
		place(self.Back, if tiny then 56 else 80)
	end
	header.Logo.Visible = draw and right > 218
	header.Logo.Position = off(12, (height - 38) / 2)
	local title = header.Title
	local left = if header.Logo.Visible then 61 else 12
	title.Position = off(left, 0)
	title.Size = off(math.max(0, right - left), height)
	title.TextSize = if small then 14 else 22
	title.Visible = right - left > (if small then 94 else 142)
	title.Text = if draw
		then "Sketchbook"
		elseif self.Mode == "Preview" then "Sword • Free"
		elseif right - left < 370 then "Tap for grip"
		else "Tap the drawing to set the grip"
end

function View:Layout()
	local root = self.Root
	local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
	local draw = self.Mode == "Draw"
	local preview = self.Mode == "Preview"
	local compact = w < 760 or h < 460
	local gap = if compact then 6 elseif h < 750 then 8 else 16
	local head = if compact then 46 else 58
	-- Share the top row with Roblox's menu when there is room. On narrow
	-- screens the header needs its own row so Back and Equip stay tappable.
	local headerX, headerY = gap, gap
	if root.AbsolutePosition.Y < 0 then
		local menuWidth = GuiService.TopbarInset.Min.X
		if w - menuWidth - gap * 2 >= 320 then
			headerX += menuWidth
		else
			headerY -= root.AbsolutePosition.Y
		end
	end
	local top = headerY + head + gap
	local available = math.max(80, h - top - gap)
	self.Compact = compact
	root.Header.Visible = not self.Focus
	root.Header.Position = off(headerX, headerY)
	root.Header.Size = off(w - headerX - gap, head)
	layoutHeader(self, w - headerX - gap, head)

	local side = if self.Left then w - gap - 268 else gap
	local rail = root.Rail
	rail.Visible = draw and compact and not self.Focus
	rail.Position = off(if self.Left then w - gap - 54 else gap, top)
	rail.Scale.Scale = math.min(1, available / 236)
	local tools, layers = root.Tools, root.LayerPanel
	local stackX = side
	if compact then
		stackX = if self.Left then math.max(gap, side - 60) else math.min(gap + 60, w - 268 - gap)
	end
	tools.Visible = draw and not self.Focus and (not compact or self.Panel == "Tools" or self.Panel == "LayerPanel")
	layers.Visible = tools.Visible
	local minimum = if available < 360 then 108 else 152
	local layerHeight = math.clamp(available - gap - 620, minimum, 284)
	if compact and self.Panel == "LayerPanel" then
		layerHeight = math.clamp(available - gap - 104, minimum, 284)
	end
	local toolsHeight = math.min(620, math.max(1, available - gap - layerHeight))
	tools.Position, tools.Size = off(stackX, top), off(268, toolsHeight)
	layers.Position, layers.Size = off(stackX, top + toolsHeight + gap), off(268, layerHeight)
	for name, height in panelHeights do
		local panel = root[name]
		panel.Visible = draw and not self.Focus and self.Panel == name
		local x = if self.Left then side - 280 else side + 280
		if compact then
			x = if self.Left then side - 60 else gap + 60
		end
		panel.Position = off(math.clamp(x, gap, math.max(gap, w - gap - 268)), top)
		panel.Size = off(268, math.min(available, height))
	end

	local grip = root.Cutout
	grip.Visible = not draw
	grip.Position = off(side, top)
	grip.Size = off(268, if preview then 212 else 96)
	if compact and not preview then
		grip.Position = off((w - 268) / 2, h - grip.Size.Y.Offset - gap)
	elseif preview and w < 620 and h > w then
		-- Leave the bottom center free for the equipped tool's hotbar slot.
		grip.Position = off((w - 268) / 2, math.max(top, h - grip.Size.Y.Offset - 80))
	end
	self.Length.Visible, self.Rotate.Visible, self.Sideways.Visible = preview, preview, preview

	local reserved = if compact then (if draw then 60 else 0) else 268 + gap
	local x = if self.Left then gap else gap + reserved
	local width = w - reserved - gap * 2
	local footer = root.Footer
	footer.Visible = draw and not self.Focus
	footer.Position = off(x + 6, h - 42 - gap)
	footer.Size = off(width - 12, 42)
	footer.Hint.Visible = width >= 574
	root.Restore.Visible = self.Focus
	local bottom = if draw then 44 + gap elseif compact then 102 else 0
	root.Stage.Position = if self.Focus then off(0, 0) else off(x, top)
	root.Stage.Size = if self.Focus then off(w, h) else off(width, math.max(32, available - bottom))
	self:PositionPaper()
end

function View:Open(name)
	self.Panel = if self.Panel ~= name then name else nil
	self:Layout()
end

function View:Show(mode: Mode, saved: boolean)
	local root = self.Root
	self.Mode = mode
	self.Focus, self.Panel = false, nil
	local draw = mode == "Draw"
	local preview = mode == "Preview"
	for _, control in { root.Header.Undo, root.Header.Redo, root.Header.Clear, root.Header.Focus, self.Create } do
		control.Visible = draw
	end
	self.Hold.Visible = draw and saved
	self.Back.Visible, self.Proceed.Visible = not draw, not draw
	self.Proceed.Text = if preview then "Equip" else "Preview"
	self.Marker.Visible = mode == "Grip"
	root.Stage.Visible = not preview
	root.BackgroundTransparency = if preview then 1 else 0
	root.Visible = mode ~= "Hold"
	self.Reopen.Visible = mode == "Hold"
	self.Notice.Visible = false
	self:Layout()
	if not draw then
		self:Magnify(0)
	end
end

function View:Edge(color)
	self.Root.Cutout.Edge.Text = if color then "Tap again to reset" else "Edge color · Auto"
	for i, ink in self.Inks do
		self.Edges[i].BackgroundColor3 = if color == ink then Color3.fromHex("BEB1FF") else Color3.new(1, 1, 1)
	end
end

return View
