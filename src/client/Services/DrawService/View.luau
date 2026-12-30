--!nonstrict
-- The UI lives in Studio, outside the Rojo tree.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local View = {}
View.__index = View

export type Mode = "Choose" | "Draw" | "Grip" | "Preview" | "Hold"
local off = UDim2.fromOffset

-- Public bindings for DrawService. The two container trees are authored in Studio.
export type View = {
	Screen: ScreenGui,
	Inventory: Frame,
	Tabs: Frame,
	Weapon: string,
	Page: string,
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
	local body = root:WaitForChild("Inspector").Body
	local cutout = root.Cutout
	if not cutout.Rotate:FindFirstChild("Track") then
		setupRotation(cutout, body)
	end
	local inks, edges = {}, {}
	for i = 1, 8 do
		inks[i] = body.Palette["Ink" .. i].Dot.BackgroundColor3
		edges[i] = cutout.Swatches["Ink" .. i]
		edges[i].Dot.BackgroundColor3 = inks[i]
	end
	local self = setmetatable({
		Screen = screen,
		Inventory = screen:WaitForChild("Inventory"),
		Tabs = root:WaitForChild("Equipment"),
		Weapon = "Sword",
		Page = "Sword",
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
	self:Show("Choose", false)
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
	self.Root.Header.Zoom.Reset.Text = math.round(self.Zoom * 100) .. "%"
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

-- Tool names live on the Studio buttons. Use one floating label so a
-- ScrollingFrame or the edge of the toolbar can't clip the text.
function View:BindTooltips(connections)
	local root = self.Root
	local tip = root.Tooltip
	local hovered
	for _, button in root:GetDescendants() do
		if not button:IsA("GuiButton") or not button:GetAttribute("Tooltip") then
			continue
		end
		local function show()
			hovered = button
			local pos = button.AbsolutePosition - root.AbsolutePosition
			local size = button.AbsoluteSize
			local left = pos.X + size.X / 2 > root.AbsoluteSize.X / 2
			tip.Text = button:GetAttribute("Tooltip")
			tip.AnchorPoint = Vector2.new(if left then 1 else 0, 0.5)
			tip.Position = off(if left then pos.X - 8 else pos.X + size.X + 8, pos.Y + size.Y / 2)
			tip.Visible = true
		end
		local function hide()
			if hovered == button then
				hovered = nil
				tip.Visible = false
			end
		end
		table.insert(connections, button.MouseEnter:Connect(show))
		table.insert(connections, button.MouseLeave:Connect(hide))
		table.insert(connections, button.SelectionGained:Connect(show))
		table.insert(connections, button.SelectionLost:Connect(hide))
		table.insert(connections, button:GetAttributeChangedSignal("Tooltip"):Connect(function()
			if hovered == button then
				tip.Text = button:GetAttribute("Tooltip")
			end
		end))
	end
end

local function layoutHeader(self, width, height)
	local header = self.Root.Header
	local draw = self.Mode == "Draw"
	local small = width < 720
	local tiny = width < 558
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
	header.Zoom.Visible = draw
	if draw then
		self.Create.Text = if small then "Create" else "Create Tool"
		place(self.Create, if tiny then 62 elseif small then 82 else 122)
		place(self.Hold, if tiny then 46 else 64)
		place(header.Focus, 40)
		place(header.Clear, if tiny then 52 else 70)
		for _, name in { "Redo", "Undo" } do
			local t = header[name]
			t.Text = if small then "" else "      " .. name
			t.Icon.Position = off(if small then 20 else 18, 19)
			place(t, if small then 40 else 84)
		end
		place(header.Zoom, if tiny then 132 else 158)
	else
		place(self.Proceed, if self.Mode == "Preview" then 132 elseif tiny then 76 else 106)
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
		elseif self.Mode == "Preview" then self.Weapon .. " • Free"
		elseif right - left < 370 then "Tap for grip"
		else "Tap the drawing to set the grip"
end

-- Portrait screens keep the entire width for the paper below the controls.
-- The 56px buttons form a second column on short screens.
local function layoutPanels(self, w, top, available, gap)
	local root = self.Root
	local inspector, tools = root.Inspector, root.Tools
	local layers, prefs = root.LayerPanel, root.Preferences
	local visible = self.Mode == "Draw" and not self.Focus
	local stacked = w < root.AbsoluteSize.Y
	local double = stacked or available < 500
	local dockLayers = if stacked then w >= 710 else available >= 510
	local panelScale = math.clamp(available / 736, 0.74, 1)
	local toolWidth = if double then 138 else 76
	local toolHeight = if stacked then 364 elseif double then 324 else 634
	local toolScale = math.min(if double then 0.84 else 1, available / toolHeight)
	if stacked then
		local rowWidth = 268 + toolWidth + (if dockLayers then 268 + gap else 0)
		panelScale = math.min(1, (w - 3 * gap) / rowWidth, available * 0.56 / toolHeight)
		toolScale = panelScale
	elseif not dockLayers then
		panelScale = 0.8
	end
	local panelWidth = math.round(268 * panelScale)
	local barWidth = math.round(toolWidth * toolScale)
	local panelX = if self.Left then w - gap - panelWidth else gap
	local barX = if self.Left then gap else w - gap - barWidth

	tools.Visible = visible
	tools.Scale.Scale = toolScale
	tools.Grid.FillDirectionMaxCells = if double then 2 else 1
	tools.Grid.CellPadding = off(6, if stacked then 16 else 6)
	tools.Position, tools.Size = off(barX, top), off(toolWidth, toolHeight)

	local height = if stacked then toolHeight else math.floor(available / panelScale)
	local bodyHeight = math.min(self.Body.CanvasSize.Y.Offset, height)
	if dockLayers then
		if not stacked then
			bodyHeight = math.min(bodyHeight, height - math.ceil(gap / panelScale) - 112)
		end
		if self.Panel == "LayerPanel" then
			self.Panel = nil
		end
	elseif bodyHeight >= 364 and bodyHeight < 410 then
		-- End below the swatches instead of clipping the size presets.
		bodyHeight = 364
	end
	inspector.Visible = visible
	inspector.Scale.Scale = panelScale
	inspector.Position, inspector.Size = off(panelX, top), off(268, bodyHeight)
	self.Body.Layers.Visible = not dockLayers

	local popupX = if self.Left then panelX - 268 - gap else panelX + panelWidth + gap
	popupX = math.clamp(popupX, gap, math.max(gap, w - 268 - gap))
	prefs.Visible = visible and self.Panel == "Preferences"
	prefs.Position, prefs.Size = off(popupX, top), off(268, math.min(available, 374))
	layers.Visible = visible and (dockLayers or self.Panel == "LayerPanel")
	layers.Close.Visible = not dockLayers
	layers.Scale.Scale = if dockLayers then panelScale else 1
	layers.Heading.Visible = dockLayers
	if stacked and dockLayers then
		local layerX = if self.Left then panelX - gap - panelWidth else panelX + gap + panelWidth
		layers.Position, layers.Size = off(layerX, top), off(268, bodyHeight)
	elseif dockLayers then
		local y = math.round(bodyHeight * panelScale) + gap
		layers.Position = off(panelX, top + y)
		layers.Size = off(268, math.min(296, (available - y) / panelScale))
	else
		layers.Position, layers.Size = off(popupX, top), off(268, math.min(available, 296))
	end

	if stacked then
		local reserved = math.round(toolHeight * toolScale) + gap
		return gap, top + reserved, w - 2 * gap, available - reserved
	end
	local left = if self.Left then barWidth else panelWidth
	return left + 2 * gap, top, w - panelWidth - barWidth - 4 * gap, available
end

function View:Layout()
	local root = self.Root
	local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
	if w <= 0 or h <= 0 then
		return
	end
	root.Tooltip.Visible = false
	local draw = self.Mode == "Draw"
	local preview = self.Mode == "Preview"
	local compact = w < 760 or h < 460
	local gap = if compact then 6 elseif h < 750 then 8 else 16
	local head = if compact then 46 else 58
	local headerX, headerY = gap, gap
	local minWidth = if self.Hold.Visible then 444 else 394
	if root.AbsolutePosition.Y < 0 then
		local menuWidth = GuiService.TopbarInset.Min.X
		if w - menuWidth - gap * 2 >= 360 then
			headerX += menuWidth
		else
			headerY -= root.AbsolutePosition.Y
		end
	end
	local top = headerY + head + gap
	local panel = self.Inventory.Panel
	local inset = math.max(0, -root.AbsolutePosition.Y)
	local portrait = h - inset > w * 1.38
	local pw, ph = if portrait then 380 else 620, if portrait then 770 else 430
	panel.Size = off(pw, ph)
	panel.Title.Size, panel.Hint.Size = off(pw, 48), off(pw, 28)
	panel.Title.TextSize = if portrait then 30 else 36
	panel.Hint.TextSize = if portrait then 14 else 17
	for i, name in { "Sword", "Crossbow" } do
		local pos = if portrait then off(45, 97 + (i - 1) * 340) else off(10 + (i - 1) * 310, 97)
		panel[name].Position = pos
		panel[name .. "Shadow"].Position = pos + off(0, 6)
	end
	panel.Fit.Scale = math.min(1.18, (w - 16) / pw, (h - inset - 12) / ph)
	panel.Position = UDim2.new(0.5, 0, 0.5, inset / 2)
	local tabs = self.Tabs
	tabs.Visible = draw and not self.Focus
	if tabs.Visible then
		local crossbow = self.Weapon == "Crossbow"
		local width = if crossbow then 462 else 238
		local fit = math.min(1, (w - gap * 2) / width)
		tabs.Fit.Scale = fit
		tabs.Position = off((w - width * fit) / 2, top)
		tabs.Main.Text = self.Weapon
		tabs.Arrow.Visible, tabs.Trap.Visible = crossbow, crossbow
		for _, tab in { tabs.Main, tabs.Arrow, tabs.Trap } do
			local active = self.Page == (if tab == tabs.Main then self.Weapon else tab.Name)
			tab.BackgroundColor3 = Color3.fromHex(if active then "6849E8" else "FFFFFF")
			tab.TextColor3 = Color3.fromHex(if active then "FFFFFF" else "2D264A")
		end
		top += math.ceil(36 * fit) + gap
	end
	local available = math.max(80, h - top - gap)
	local headerWidth = w - headerX - gap
	local scale = if draw then math.min(1, headerWidth / minWidth) else 1
	root.Header.Visible = not self.Focus
	root.Header.Scale.Scale = scale
	root.Header.Position = off(headerX, headerY + head * (1 - scale) / 2)
	root.Header.Size = off(headerWidth / scale, head)
	layoutHeader(self, headerWidth / scale, head)

	local x, y, width, height = layoutPanels(self, w, top, available, gap)
	local grip = root.Cutout
	grip.Visible = not draw
	if not draw then
		grip.Position = off(if self.Left then w - gap - 268 else gap, top)
		grip.Size = off(268, if preview then 212 else 96)
		x, y, width, height = gap, top, w - 2 * gap, available
		if not compact then
			width -= 268 + gap
			if not self.Left then
				x += 268 + gap
			end
		elseif not preview then
			grip.Position = off((w - 268) / 2, h - 96 - gap)
			height -= 102
		elseif w < 620 and h > w then
			grip.Position = off((w - 268) / 2, math.max(top, h - 212 - 80))
		end
	end
	self.Length.Visible, self.Rotate.Visible, self.Sideways.Visible = preview, preview, preview
	root.Restore.Visible = self.Focus
	root.Restore.Position = off(w - root.Restore.Size.X.Offset - gap, headerY)
	root.Stage.Position = if self.Focus then off(0, 0) else off(x, y)
	root.Stage.Size = if self.Focus then off(w, h) else off(math.max(32, width), math.max(32, height))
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
	self.Proceed.Text = if preview then "Share & Equip" else "Preview"
	self.Marker.Visible = mode == "Grip"
	root.Stage.Visible = not preview
	root.BackgroundTransparency = if preview then 1 else 0
	self.Inventory.Visible = mode == "Choose"
	root.Visible = mode ~= "Hold" and mode ~= "Choose"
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
