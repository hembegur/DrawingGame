--!strict

local Players = game:GetService("Players")

local View = {}
export type Mode = "Draw" | "Grip" | "Preview" | "Hold"

local function button(parent: Instance, name: string): TextButton
	return parent:WaitForChild(name) :: TextButton
end

function View.new()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local screen = playerGui:WaitForChild("Sketchbook") :: ScreenGui
	local root = screen:WaitForChild("Workspace") :: Frame
	local header = root:WaitForChild("Header") :: Frame
	local title = header:WaitForChild("Title") :: TextLabel
	local undo = button(header, "Undo")
	local redo = button(header, "Redo")
	local clear = button(header, "Clear")
	local create = button(header, "Create Tool")
	local hold = button(header, "Hold")
	local back = button(header, "Back")
	local proceed = button(header, "Preview")
	local reopen = button(screen, "Reopen")
	local notice = screen:WaitForChild("Notice") :: TextLabel

	local area = root:WaitForChild("PaperArea") :: Frame
	local canvas = area:WaitForChild("Paper") :: ImageLabel
	local marker = canvas:WaitForChild("Grip") :: Frame
	local bar = root:WaitForChild("Tools") :: Frame
	local controls = bar:WaitForChild("Controls") :: Frame
	local palette = bar:WaitForChild("Palette") :: Frame
	local pen = button(controls, "Pen")
	local eraser = button(controls, "Eraser")
	local length = button(controls, "Size")
	local rotate = button(controls, "Rotate")
	local edge = controls:WaitForChild("Edge") :: TextLabel

	local sizes: { TextButton } = {}
	local radii: { number } = {}
	for i, name in { "Radius2", "Radius6", "Radius15" } do
		sizes[i] = button(controls, name)
		radii[i] = sizes[i]:GetAttribute("Radius") :: number
	end
	local colors: { TextButton } = {}
	local inks: { Color3 } = {}
	for i = 1, 8 do
		colors[i] = button(palette, "Ink" .. i)
		inks[i] = (colors[i]:WaitForChild("Dot") :: Frame).BackgroundColor3
	end

	-- The Studio layout is the wide drawing view. Restore its defaults after a mode or size change.
	local heading, headingSize, headingColor = title.Text, title.TextSize, title.TextColor3
	local createText, previewText = create.Text, proceed.Text
	local headerSize, barSize, barPosition = header.Size, bar.Size, bar.Position
	local areaSize, areaPosition = area.Size, area.Position
	local createSize, createPosition = create.Size, create.Position
	local holdSize, holdPosition = hold.Size, hold.Position
	local controlsPosition = controls.Position
	local palettePosition, paletteSize = palette.Position, palette.Size
	local mode: Mode = "Draw"
	local hasTool = false
	local function layout()
		local width, height = root.AbsoluteSize.X, root.AbsoluteSize.Y
		local compact = width < 680
		local tight = height < 480 or width < 360
		local margin = if tight then 6 else -barPosition.Y.Offset
		local barHeight = if compact then 100 else barSize.Y.Offset
		local headHeight = if tight then 50 else headerSize.Y.Offset
		header.Size = if tight then UDim2.new(1, -2 * margin, 0, headHeight) else headerSize
		bar.Size = if compact then UDim2.fromOffset(math.min(350, width - 12), barHeight) else barSize
		bar.Position = if tight then UDim2.new(0.5, 0, 1, -margin) else barPosition
		controls.Position = if compact then UDim2.new(0.5, -147, 0, 9) else controlsPosition
		palette.Size = if compact then UDim2.new(1, -12, 0, 40) else paletteSize
		palette.Position = if compact then UDim2.new(1, -6, 0, 52) else palettePosition
		if compact or tight then
			area.Size = UDim2.new(1, -2 * margin, 1, -headHeight - barHeight - 3 * margin)
			area.Position = UDim2.new(0.5, 0, 0.5, (headHeight - barHeight) / 2 - margin)
		else
			area.Size, area.Position = areaSize, areaPosition
		end

		local drawing = mode == "Draw"
		local preview = mode == "Preview"
		local headerWidth = width - 2 * margin
		title.TextSize = if compact then 15 elseif drawing then headingSize else 20
		title.Text = if drawing then heading elseif preview then "Sword • Free"
			elseif width < 450 then "Tap for grip" else "Tap the drawing to set the grip"
		title.Visible = not drawing or headerWidth > (if hasTool then 555 else 485)
		title.Size = UDim2.new(1, if drawing then -322 else -188, 1, 0)
		title.TextColor3 = if preview then Color3.new(1, 1, 1) else headingColor
		title.TextStrokeTransparency = if preview then 0.25 else 1
		if not compact then
			create.Size, create.Position, create.Text = createSize, createPosition, createText
			hold.Size, hold.Position = holdSize, holdPosition
			return
		end
		local room = headerWidth - (if hasTool then 271 else 205)
		local createWidth = math.clamp(room, 62, 108)
		create.Size = UDim2.fromOffset(createWidth, 40)
		create.Text = if createWidth < 98 then "Create" else createText
		create.Position = UDim2.new(1, -205 - createWidth / 2, 0.5, 0)
		hold.Size = UDim2.fromOffset(math.clamp(room - 2, 36, 60), 40)
		hold.Position = UDim2.new(1, -211 - createWidth - hold.Size.X.Offset / 2, 0.5, 0)
	end

	local function show(nextMode: Mode, saved: boolean)
		hasTool = saved
		mode = nextMode
		notice.Visible = false
		local drawing = mode == "Draw"
		local preview = mode == "Preview"
		for _, control in { undo, redo, clear, create, pen, eraser, table.unpack(sizes) } do
			control.Visible = drawing
		end
		hold.Visible = drawing and hasTool
		back.Visible = not drawing
		proceed.Visible = not drawing
		proceed.Text = if preview then "Equip" else previewText
		marker.Visible = mode == "Grip"
		length.Visible = preview
		rotate.Visible = preview
		edge.Visible = not drawing
		edge.Position = UDim2.new(0, if preview then 250 else 147, 0.5, 0)
		edge.Size = UDim2.fromOffset(if preview then 96 else 220, 40)
		edge.Text = if preview then "Edge color" else "Choose edge color"
		area.Visible = not preview
		root.BackgroundTransparency = if preview then 1 else 0
		root.Visible = mode ~= "Hold"
		reopen.Visible = mode == "Hold"
		layout()
	end

	local active, inactive = pen.BackgroundColor3, eraser.BackgroundColor3
	local light, dark = pen.TextColor3, eraser.TextColor3
	local sizeHighlight, inkHighlight = sizes[2].BackgroundColor3, colors[1].BackgroundColor3
	local function refresh(erasing: boolean, radius: number, color: Color3, canUndo: boolean, canRedo: boolean)
		pen.BackgroundColor3 = if erasing then inactive else active
		eraser.BackgroundColor3 = if erasing then active else inactive
		pen.TextColor3 = if erasing then dark else light
		eraser.TextColor3 = if erasing then light else dark
		for i, item in ipairs(sizes) do
			item.BackgroundColor3 = if radii[i] == radius then sizeHighlight else bar.BackgroundColor3
		end
		for i, item in ipairs(colors) do
			item.BackgroundColor3 = if not erasing and inks[i] == color then inkHighlight else bar.BackgroundColor3
		end
		undo.Interactable = canUndo
		redo.Interactable = canRedo
		undo.TextTransparency = if canUndo then 0 else 0.6
		redo.TextTransparency = if canRedo then 0 else 0.6
	end

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	show("Draw", false)

	return {
		Screen = screen, Canvas = canvas, Refresh = refresh, Show = show,
		Create = create, Hold = hold, Back = back, Proceed = proceed, Reopen = reopen,
		Length = length, Rotate = rotate, Marker = marker, Notice = notice,
		Pen = pen, Eraser = eraser, Sizes = sizes, Colors = colors, Radii = radii, Inks = inks,
		Undo = undo, Redo = redo, Clear = clear,
	}
end

export type View = typeof(View.new())

return View
