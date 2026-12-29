--!nonstrict

local AssetService = game:GetService("AssetService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")

local Access = require(script.Parent.Access)
local Painting = require(script.Parent.Painting)
local View = require(script.Parent.View)
local Palette = require(script.Parent.Palette)
local Raster = require(script.Parent.Raster)

local Editor = {}
Editor.__index = Editor

local tools = { "Brush", "Pencil", "Airbrush", "Eraser", "Fill", "Line", "Picker", "Lasso", "Stamp", "Pan" }
local hints = {
	Brush = "Drag to paint",
	Pencil = "Drag to sketch",
	Airbrush = "Hold to build up shading",
	Eraser = "Drag to remove ink",
	Fill = "Tap to fill on the active layer",
	Line = "Drag between two points",
	Picker = "Tap the paper to sample a color",
	Lasso = "Trace around part of the drawing",
	Move = "Drag to move the selection",
	Stamp = "Tap to place a stamp",
	Pan = "Drag to pan. Tap the zoom % to reset.",
}
local white, ink, purple = Color3.new(1, 1, 1), Color3.fromHex("282541"), Color3.fromHex("6849E8")
local soft = Color3.fromHex("F1EFFF")

type Callback = () -> ()
type Action = (TextButton, Callback) -> ()
type Rotate = (TextButton, number) -> ()
export type Editor = {
	Bind: (Editor, Action, (Callback) -> (), { RBXScriptConnection }, (Vector2) -> (), Rotate) -> (),
	Refresh: (Editor) -> (),
	Finish: (Editor) -> (),
	Destroy: (Editor) -> (),
}

function Editor.new(view: View.View, painting: Painting.Painting, notice: (string) -> ()): Editor
	local brush = {
		Tool = "Brush",
		Radius = 6,
		Color = view.Inks[1],
		Transparency = 0,
		Mirror = "Off",
		Global = false,
		Square = false,
		Stamp = "Star",
	}
	local context = Instance.new("InputContext")
	context.Name = "SketchbookInputs"
	context.Priority = 2000
	context.Sink = true
	local sample = AssetService:CreateEditableImage({ Size = Vector2.new(236, 42) })
	if sample then
		(view.Body:WaitForChild("Sample") :: ImageLabel).ImageContent = Content.fromObject(sample)
	end
	view.Canvas.ImageContent = Content.fromObject(painting.Image)
	return setmetatable({
		View = view,
		Painting = painting,
		Notice = notice,
		Brush = brush,
		Palette = Palette.new(view, brush),
		LayerRows = {},
		Context = context,
		Sample = sample,
		Sizes = { Eraser = 15, Airbrush = 22, Pencil = 3, Stamp = 14 },
		Previous = "Brush",
		AirTime = 0,
	}, Editor)
end

function Editor:Select(tool)
	if tool == "Stamp" and not Access("StampTool") then
		return
	end
	local b = self.Brush
	self.Painting:Deselect()
	if tool == "Picker" and b.Tool ~= "Picker" then
		self.Previous = if b.Tool == "Eraser" or b.Tool == "Lasso" or b.Tool == "Pan" then "Brush" else b.Tool
	end
	self.Sizes[b.Tool] = b.Radius
	b.Tool = tool
	b.Radius = self.Sizes[tool] or 6
end

function Editor:Preview()
	local image, brush = self.Sample, self.Brush
	if not image then
		return
	end
	local key = table.concat(
		{ brush.Tool, brush.Radius, brush.Color:ToHex(), brush.Transparency, tostring(brush.Square), brush.Stamp },
		":"
	)
	if self.SampleKey == key then
		return
	end
	self.SampleKey = key
	local width = self.View.Body.Sample.Size.X.Offset
	local size = Vector2.new(width, 42)
	local pixels = buffer.create(width * 42 * 4)
	local before
	local style = table.clone(brush)
	if style.Tool == "Eraser" then
		before = buffer.create(buffer.len(pixels))
		for i = 0, buffer.len(before) - 4, 4 do
			buffer.writeu32(before, i, 0xffdfb399)
		end
		buffer.copy(pixels, 0, before)
	end
	style.Radius *= (if style.Tool == "Stamp" then 0.15 else 0.45) * 768 / width
	if style.Tool == "Stamp" then
		local p = Vector2.new(width / 2, 21)
		Raster.stroke(pixels, before, size, p, p, style)
	elseif style.Tool == "Airbrush" then
		for x = 22, width - 22, 2 do
			local p = Vector2.new(x, 21)
			Raster.stroke(pixels, before, size, p, p, style)
		end
	else
		Raster.stroke(pixels, before, size, Vector2.new(24, 21), Vector2.new(width - 24, 21), style)
	end
	-- Use one allocation for both preview widths.
	self.View.Body.Sample.ImageRectSize = size
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
end

function Editor:Layers()
	local view, painting = self.View, self.Painting
	local page = view.Root.LayerPanel.Page
	local rows = page.Rows
	page.DeleteLayer.Interactable = #painting.Layers > 1
	page.DeleteLayer.TextTransparency = if page.DeleteLayer.Interactable then 0 else 0.5
	-- Layers stay visible while drawing. Keep the buttons and their bindings
	-- alive across brush updates, including when a pointer is held down.
	while #self.LayerRows > #painting.Layers do
		table.remove(self.LayerRows):Destroy()
	end
	rows.CanvasSize = UDim2.fromOffset(0, #painting.Layers * 44)
	for i, layer in painting.Layers do
		local row = self.LayerRows[i]
		if not row then
			row = rows.Template:Clone()
			self.LayerRows[i] = row
			self.Action(row.Select, function()
				painting:Layer("Select", i)
			end)
			self.Action(row.Toggle, function()
				painting:Layer("Visible", i)
			end)
			row.Visible = true
			row.Parent = rows
		end
		row.Name = layer.Name
		row.Position = UDim2.fromOffset(6, (#painting.Layers - i) * 44)
		row.Select.Text = layer.Name
		row.Select.BackgroundColor3 = if i == painting.Active then purple else soft
		row.Select.TextColor3 = if i == painting.Active then white else ink
		row.Toggle.Text = if layer.Visible then "Hide" else "Show"
		row.Select.TextTransparency = if layer.Visible then 0 else 0.45
	end
end

function Editor:Refresh()
	local view, b, painting = self.View, self.Brush, self.Painting
	self.Context.Enabled = view.Mode == "Draw"
	view.Canvas.Guide.Visible = self.Context.Enabled and b.Mirror ~= "Off"
	if not self.Context.Enabled then
		return
	end
	local root, body = view.Root, view.Body
	local current = if painting.Selection then "Move" else b.Tool
	root.Footer.Hint.Text = current .. "    /    " .. hints[current]
	for _, name in tools do
		local t = body.Controls[name]
		local selected = name == b.Tool
		t.BackgroundColor3 = if selected then purple else Color3.fromHex("F5F4FC")
		t.Caption.TextColor3 = if selected then white else ink
		for _, segment in t.Icon:GetChildren() do
			segment.BackgroundColor3 = t.Caption.TextColor3
		end
	end
	body.Controls.Stamp.Visible = Access("StampTool")
	body.Mirror.Visible = Access("ToolsPlus")
	body.Mirror.Text = "      " .. (if b.Mirror == "Off" then "Mirror off" else b.Mirror)
	body.Mirror.BackgroundColor3 = if b.Mirror == "Off" then soft else Color3.fromHex("DBD4FF")
	local vertical = b.Mirror == "Vertical"
	view.Canvas.Guide.Size = if vertical then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1)
	view.Canvas.Guide.Position = if vertical then UDim2.fromScale(0.5, 0) else UDim2.fromScale(0, 0.5)
	local options = {
		Line = if b.Square then "Square ends" else "Round ends",
		Fill = if b.Global then "Global fill" else "Local fill",
		Stamp = b.Stamp,
		Lasso = if painting.Selection then "Deselect" else "Trace area",
	}
	body.Option.Visible = options[b.Tool] ~= nil
	body.Option.Text = options[b.Tool] or ""
	body.Option.Interactable = b.Tool ~= "Lasso" or painting.Selection ~= nil
	body.Sample.Size = UDim2.fromOffset(if body.Option.Visible then 112 else 236, 42)
	body.Width.Text = "Size   " .. b.Radius * 2
	body.Percent.Text = math.round(b.Transparency * 100) .. "%"
	View.slider(body.WidthSlider, (b.Radius - 1) / 39)
	View.slider(body.AlphaSlider, b.Transparency)
	for _, r in { 2, 6, 15, 28 } do
		local t = body["Radius" .. r]
		t.Visible = Access("PalettesPlus")
		t.BackgroundColor3 = if b.Radius == r then Color3.fromHex("DCD5FF") else soft
	end
	local settings = root.Preferences.Page
	settings.Left.Text = "Left-handed      " .. (if view.Left then "On" else "Off")
	settings.Maximum.Text = "Max quality      " .. (if painting:Maximum() then "On" else "Off")
	for name, enabled in { Undo = painting:CanUndo(), Redo = painting:CanRedo() } do
		local t = root.Header[name]
		t.Interactable = enabled
		t.TextTransparency = if enabled then 0 else 0.6
		for _, part in t.Icon:GetChildren() do
			part.BackgroundTransparency = t.TextTransparency
		end
	end
	self.Palette:Refresh()
	self:Preview()
	self:Layers()
end

function Editor:Finish()
	if not self.Pointer then
		return
	end
	local finish = self.OnEnd
	self.Pointer, self.OnMove, self.OnEnd = nil, nil, nil
	self.AirPoint, self.AirTime = nil, 0
	if finish then
		finish()
	end
	self.Painting:Finish()
end

local function position(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function inside(frame: GuiObject, point: Vector2)
	local p = point - frame.AbsolutePosition
	return p.X >= 0 and p.Y >= 0 and p.X < frame.AbsoluteSize.X and p.Y < frame.AbsoluteSize.Y
end

function Editor:Canvas(start: Vector2, grip: (Vector2) -> ())
	local view, b, painting = self.View, self.Brush, self.Painting
	if not inside(view.Root.Stage, start) then
		return
	end
	if view.Panel then
		view:Open(nil)
	end
	local tool = if view.Mode == "Grip" then "Grip" else b.Tool
	if tool == "Pan" then
		local origin: Vector2 = view.Offset
		self.OnMove = function(point: Vector2)
			view.Offset = origin + point - start
			view:PositionPaper()
		end
		return
	end
	if tool ~= "Picker" and tool ~= "Grip" and not painting.Layers[painting.Active].Visible then
		self.Notice("Show the active layer before drawing.")
		return
	end

	local first, last
	local moving = tool == "Lasso" and painting.Selection ~= nil
	if moving and not Access("ToolsPlus") then
		return
	end
	self.OnMove = function(point: Vector2)
		local canvas: ImageLabel = view.Canvas
		if not inside(canvas, point) or not inside(view.Root.Stage, point) then
			self.AirPoint, last = nil, nil
			return
		end
		local uv = (point - canvas.AbsolutePosition) / canvas.AbsoluteSize
		if tool == "Grip" then
			grip(uv * painting.Image.Size)
			return
		end
		local coord = uv * (painting.Image.Size - Vector2.one)
		local pixel = Vector2.new(math.round(coord.X), math.round(coord.Y))
		if tool == "Picker" then
			self.Palette:Choose(painting:Sample(pixel))
			self:Select(self.Previous)
			self.OnMove = nil
		elseif tool == "Lasso" then
			if moving then
				if first and (pixel ~= first or painting.Selection.Base) then
					painting:Move(pixel - first)
				end
			else
				painting:Lasso(pixel, not first)
			end
		elseif tool == "Stamp" or tool == "Fill" then
			painting:Begin()
			painting:Stroke(pixel, pixel, b)
			self.OnMove = nil
		else
			if not first then
				painting:Begin()
			end
			local a = if tool == "Line" then first else last
			painting:Stroke(a or pixel, pixel, b)
			if tool == "Airbrush" then
				self.AirPoint = pixel
			end
		end
		first, last = first or pixel, pixel
	end
	self.OnEnd = function()
		if tool == "Lasso" then
			if moving then
				painting:Deselect()
			elseif painting:CloseLasso() then
				self.Notice("Drag the selection to move it.")
			end
		end
	end
	self.OnMove(start)
end

function Editor:Shortcuts(perform)
	local function bind(key, ctrl, callback)
		local action = Instance.new("InputAction")
		action.Name, action.Type = key.Name, Enum.InputActionType.Bool
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		if ctrl then
			binding.PrimaryModifier = Enum.KeyCode.LeftControl
		end
		binding.Parent = action
		if ctrl then
			local right = binding:Clone()
			right.PrimaryModifier = Enum.KeyCode.RightControl
			right.Parent = action
		end
		action.Pressed:Connect(function()
			if not Input:GetFocusedTextBox() and not GuiService.MenuIsOpen then
				perform(callback)
			end
		end)
		action.Parent = self.Context
	end
	local key = Enum.KeyCode
	for i, code in { key.One, key.Two, key.Three, key.Four, key.Five, key.Six, key.Seven } do
		bind(code, false, function()
			self:Select(tools[i])
		end)
	end
	bind(key.Z, true, function()
		self.Painting:History(Input:IsKeyDown(key.LeftShift) or Input:IsKeyDown(key.RightShift))
	end)
	bind(key.Y, true, function()
		self.Painting:History(true)
	end)
	self.Context.Parent = ReplicatedStorage
end

function Editor:Bind(action, perform, connections, grip, rotate)
	self.Action = action
	local b, view, painting = self.Brush, self.View, self.Painting
	local body, root = view.Body, view.Root
	local function connect(signal, callback)
		table.insert(connections, signal:Connect(callback))
	end
	local function pointer(control, begin)
		control.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			if self.Pointer or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch) then
				return
			end
			local rotation = control == view.Rotate or control == view.Sideways
			if rotation and view.Mode ~= "Preview" then
				return
			end
			if not rotation and view.Mode ~= "Draw" and view.Mode ~= "Grip" then
				return
			end
			self.Pointer = input
			view.Notice.Visible = false
			begin(position(input))
			self:Refresh()
		end)
	end
	local function drag(control: GuiObject, move: (Vector2) -> (), finish: Callback?)
		pointer(control, function(start)
			local scroll = control:FindFirstAncestorWhichIsA("ScrollingFrame")
			if scroll then
				scroll.ScrollingEnabled = false
			end
			self.OnMove = function(point: Vector2)
				local t = (point - control.AbsolutePosition) / control.AbsoluteSize
				move(Vector2.new(math.clamp(t.X, 0, 1), math.clamp(t.Y, 0, 1)))
				self:Refresh()
			end
			self.OnEnd = function()
				if scroll then
					scroll.ScrollingEnabled = true
				end
				if finish then
					finish()
				end
			end
			self.OnMove(start)
		end)
	end
	pointer(view.Canvas, function(point: Vector2)
		self:Canvas(point, grip)
	end)
	connect(Input.InputChanged, function(input)
		local kind = input.UserInputType
		local held = self.Pointer
		if not held then
			if
				kind == Enum.UserInputType.MouseWheel
				and view.Mode == "Draw"
				and not view.Panel
				and inside(root.Stage, position(input))
			then
				view:Magnify(1.25 ^ input.Position.Z, position(input))
			end
			return
		end
		if held.UserInputType == Enum.UserInputType.Touch then
			if input ~= held then
				return
			end
		elseif kind ~= Enum.UserInputType.MouseMovement then
			return
		end
		if self.OnMove then
			self.OnMove(position(input))
		end
	end)
	local function finish()
		if self.Pointer then
			self:Finish()
			self:Refresh()
		end
	end
	connect(Input.InputEnded, function(input)
		local held = self.Pointer
		if
			held
			and (
				held == input
				or (
					held.UserInputType == Enum.UserInputType.MouseButton1
					and input.UserInputType == Enum.UserInputType.MouseButton1
				)
			)
		then
			finish()
		end
	end)
	connect(Input.WindowFocusReleased, finish)
	connect(GuiService.MenuOpened, finish)
	connect(root:GetPropertyChangedSignal("AbsoluteSize"), finish)
	connect(GuiService:GetPropertyChangedSignal("TopbarInset"), function()
		view:Layout()
	end)
	connect(RunService.PreRender, function(dt)
		if self.AirPoint then
			self.AirTime += dt
			if self.AirTime >= 1 / 24 then
				self.AirTime = 0
				painting:Stroke(self.AirPoint, self.AirPoint, b)
			end
		end
		painting:Flush()
	end)
	self:Shortcuts(perform)
	self.Palette:Bind(action, drag, function()
		if b.Tool == "Eraser" or b.Tool == "Picker" or b.Tool == "Lasso" or b.Tool == "Pan" then
			self:Select("Brush")
		end
	end)
	for _, name in tools do
		action(body.Controls[name], function()
			self:Select(name)
			if view.Compact and name ~= "Line" and name ~= "Stamp" and name ~= "Fill" then
				view:Open(nil)
			end
		end)
	end
	action(body.Mirror, function()
		if Access("ToolsPlus") then
			b.Mirror = if b.Mirror == "Off" then "Vertical" elseif b.Mirror == "Vertical" then "Horizontal" else "Off"
		end
	end)
	action(body.Option, function()
		if b.Tool == "Line" then
			b.Square = not b.Square
		elseif b.Tool == "Fill" then
			b.Global = not b.Global
		elseif b.Tool == "Stamp" then
			b.Stamp = if b.Stamp == "Star" then "Heart" elseif b.Stamp == "Heart" then "Bolt" else "Star"
		elseif b.Tool == "Lasso" then
			painting:Deselect()
		end
		if view.Compact then
			view:Open(nil)
		end
	end)
	drag(body.WidthSlider, function(p)
		b.Radius = 1 + math.round(p.X * 39)
	end)
	drag(body.AlphaSlider, function(p)
		b.Transparency = math.round(p.X * 100) / 100
	end)
	for _, control in { view.Rotate, view.Sideways } do
		drag(control, function(p)
			rotate(control, math.round(p.X * 360))
		end)
	end
	for _, r in { 2, 6, 15, 28 } do
		local preset = body["Radius" .. r]
		action(preset, function()
			b.Radius = preset:GetAttribute("Radius")
		end)
	end
	action(root.Header.Undo, function()
		painting:History(false)
	end)
	action(root.Header.Redo, function()
		painting:History(true)
	end)
	action(root.Header.Clear, function()
		painting:Clear()
	end)
	action(root.Header.Focus, function()
		view.Focus = true
		view:Open(nil)
	end)
	action(root.Restore, function()
		view.Focus = false
		view:Layout()
	end)
	action(root.Footer.Zoom.In, function()
		view:Magnify(1.25)
	end)
	action(root.Footer.Zoom.Out, function()
		view:Magnify(0.8)
	end)
	action(root.Footer.Zoom.Reset, function()
		view:Magnify(0)
	end)
	action(root.Rail.Menu, function()
		view:Open("Tools")
	end)
	action(root.Rail.Eraser, function()
		self:Select(if b.Tool == "Eraser" then "Brush" else "Eraser")
		view:Open(nil)
	end)
	for _, bar in { root.Rail, body } do
		action(bar.Color, function()
			view:Open("Colors")
		end)
		action(bar.Settings, function()
			view:Open("Preferences")
		end)
	end
	action(root.Rail.Layers, function()
		view:Open("LayerPanel")
	end)
	for _, panel in { root.Colors, root.Preferences, root.Reference } do
		action(panel.Close, function()
			view:Open(nil)
		end)
	end
	local layers = root.LayerPanel.Page
	action(layers.Add, function()
		if #painting.Layers < 3 or Access("MoreLayers") then
			painting:Layer("Add", painting.Active)
			layers.Rows.CanvasPosition = Vector2.zero
		end
	end)
	action(layers.DeleteLayer, function()
		if #painting.Layers > 1 then
			painting:Layer("Remove", painting.Active)
		end
	end)
	action(root.Preferences.Page.Left, function()
		view.Left = not view.Left
		view:Layout()
	end)
	action(root.Preferences.Page.Maximum, function()
		if painting:ToggleQuality() then
			view.Canvas.ImageContent = Content.fromObject(painting.Image)
		else
			self.Notice("Not enough image memory. Your drawing is unchanged.")
		end
	end)
end

function Editor:Destroy()
	self:Finish()
	self.Context:Destroy()
	self.Palette:Destroy()
	if self.Sample then
		self.Sample:Destroy()
	end
end

return Editor
