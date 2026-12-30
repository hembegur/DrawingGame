--!strict

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Raster = require(ReplicatedStorage.Shared.Drawing.Raster)

local Painting = {}
Painting.__index = Painting

local HISTORY_LIMIT = 6
local NORMAL = Vector2.new(768, 576)
local MAXIMUM = Raster.MaxSize

type Layer = { Name: string, Visible: boolean, Pixels: buffer? }
type State = { Layers: { Layer }, Active: number }
type Page = State & { Size: Vector2, Serial: number, Undo: { State }, Redo: { State } }
type Bounds = { Left: number, Top: number, Right: number, Bottom: number }
type Selection = { Points: { Vector2 }, Rows: { { number } }, Offset: Vector2, Base: buffer? }

export type Painting = typeof(setmetatable(
	{} :: {
		Image: EditableImage,
		Layers: { Layer },
		Active: number,
		Selection: Selection?,
		_serial: number,
		_page: string,
		_pages: { [string]: Page },
		_undo: { State },
		_redo: { State },
		_dirty: Bounds?,
		_before: buffer?,
		_preview: Bounds?,
		_pixels: buffer?,
	},
	Painting
))

local function newLayer(id: number): Layer
	return { Name = "Layer " .. id, Visible = true, Pixels = nil }
end

function Painting.new(): Painting
	local image = AssetService:CreateEditableImage({ Size = NORMAL })
		or AssetService:CreateEditableImage({ Size = NORMAL / 2 })
	assert(image, "Not enough memory to create the drawing canvas")
	return setmetatable({
		Image = image,
		Layers = { newLayer(1) },
		Active = 1,
		_serial = 1,
		_page = "Sword",
		_pages = {} :: { [string]: Page },
		_undo = {} :: { State },
		_redo = {} :: { State },
	}, Painting) :: Painting
end

local function mark(self: Painting, bounds: Bounds?)
	local size = self.Image.Size
	local b = bounds or { Left = 0, Top = 0, Right = size.X - 1, Bottom = size.Y - 1 }
	local old = self._dirty
	if old then
		old.Left, old.Top = math.min(old.Left, b.Left), math.min(old.Top, b.Top)
		old.Right, old.Bottom = math.max(old.Right, b.Right), math.max(old.Bottom, b.Bottom)
	else
		self._dirty = table.clone(b)
	end
end

-- Compose only the damaged rectangle. The display image also serves as the
-- flattened source for the eyedropper and both faces of an equipped cutout.
function Painting.Flush(self: Painting)
	local dirty = self._dirty
	if not dirty then
		return
	end
	self._dirty = nil
	local width = self.Image.Size.X
	local w, h = dirty.Right - dirty.Left + 1, dirty.Bottom - dirty.Top + 1
	local origin = Vector2.new(dirty.Left, dirty.Top)
	local result = buffer.create(w * h * 4)
	local first = true
	for _, layer in self.Layers do
		local src = layer.Pixels
		if not src or not layer.Visible then
			continue
		end
		for y = 0, h - 1 do
			local row = 4 * ((y + dirty.Top) * width + dirty.Left)
			local dest = y * w * 4
			if first then
				buffer.copy(result, dest, src, row, w * 4)
			else
				for x = 0, (w - 1) * 4, 4 do
					local pixel = buffer.readu32(src, row + x)
					if pixel > 0 then
						buffer.writeu32(result, dest + x, Raster.over(buffer.readu32(result, dest + x), pixel))
					end
				end
			end
		end
		first = false
	end
	self.Image:WritePixelsBuffer(origin, Vector2.new(w, h), result)
	local selection = self.Selection
	if selection then
		local points = selection.Points
		local last = points[#points]
		for _, p in points do
			local a, b = last + selection.Offset, p + selection.Offset
			self.Image:DrawLine(a, b, Color3.fromHex("6542eb"), 0, Enum.ImageCombineType.Overwrite)
			last = p
		end
	end
end

function Painting.Sample(self: Painting, point: Vector2): Color3
	self:Flush()
	local pixel = buffer.readu32(self.Image:ReadPixelsBuffer(point, Vector2.one), 0)
	return Raster.color(Raster.over(0xffffffff, pixel))
end

-- Snapshots share unchanged layer buffers. Only the edited layer is copied,
-- and empty layers don't allocate a pixel buffer until their first mark.
local function snapshot(self: Painting): State
	local layers = {}
	for i, layer in self.Layers do
		layers[i] = table.clone(layer)
	end
	return { Layers = layers, Active = self.Active }
end

local function record(self: Painting)
	table.clear(self._redo)
	if #self._undo == HISTORY_LIMIT then
		table.remove(self._undo, 1)
	end
	table.insert(self._undo, snapshot(self))
end

function Painting.Deselect(self: Painting)
	if self.Selection then
		self.Selection = nil
		mark(self)
	end
end

function Painting.History(self: Painting, redo: boolean)
	self:Deselect()
	local from, to = self._undo, self._redo
	if redo then
		from, to = to, from
	end
	local state = table.remove(from)
	if state then
		table.insert(to, snapshot(self))
		self.Layers, self.Active = state.Layers, state.Active
		mark(self)
	end
end

function Painting.CanUndo(self: Painting): boolean
	return #self._undo > 0
end

function Painting.CanRedo(self: Painting): boolean
	return #self._redo > 0
end

function Painting.Clear(self: Painting)
	self:Deselect()
	record(self)
	for _, layer in self.Layers do
		layer.Pixels = nil
	end
	mark(self)
end

function Painting.Layer(self: Painting, action: string, index: number)
	self:Deselect()
	if action == "Select" then
		self.Active = index
		return
	end
	record(self)
	if action == "Add" then
		self._serial += 1
		table.insert(self.Layers, newLayer(self._serial))
		self.Active = #self.Layers
	elseif action == "Remove" and #self.Layers > 1 then
		table.remove(self.Layers, index)
		self.Active = math.min(self.Active, #self.Layers)
	elseif action == "Visible" then
		local layer = self.Layers[index]
		layer.Visible = not layer.Visible
	end
	mark(self)
end

local function copy(size: Vector2, source: buffer?): buffer
	local result = buffer.create(size.X * size.Y * 4)
	if source then
		buffer.copy(result, 0, source)
	end
	return result
end

function Painting.Begin(self: Painting)
	local layer = self.Layers[self.Active]
	record(self)
	self._before = layer.Pixels
	self._pixels = copy(self.Image.Size, layer.Pixels)
	layer.Pixels = self._pixels
end

function Painting.Finish(self: Painting)
	self._before, self._pixels, self._preview = nil, nil, nil
end

local function reflect(p: Vector2, size: Vector2, axis: string): Vector2
	if axis == "Vertical" then
		return Vector2.new(size.X - 1 - p.X, p.Y)
	end
	return Vector2.new(p.X, size.Y - 1 - p.Y)
end

function Painting.Stroke(self: Painting, a: Vector2, b: Vector2, brush: Raster.Brush)
	local pixels = assert(self._pixels, "Begin a stroke before painting")
	local size = self.Image.Size
	local before = self._before
	if brush.Tool == "Line" and self._preview then
		if before then
			buffer.copy(pixels, 0, before)
		else
			buffer.fill(pixels, 0, 0)
		end
		mark(self, self._preview)
		self._preview = nil
	end
	local function draw(start: Vector2, stop: Vector2)
		if brush.Tool == "Fill" then
			if Raster.fill(pixels, size, stop, brush) then
				mark(self)
			end
			return
		end
		local pad = math.ceil(brush.Radius * size.X / NORMAL.X * 1.5) + 1
		local bounds = {
			Left = math.max(0, math.floor(math.min(start.X, stop.X)) - pad),
			Top = math.max(0, math.floor(math.min(start.Y, stop.Y)) - pad),
			Right = math.min(size.X - 1, math.ceil(math.max(start.X, stop.X)) + pad),
			Bottom = math.min(size.Y - 1, math.ceil(math.max(start.Y, stop.Y)) + pad),
		}
		if brush.Tool == "Airbrush" then
			local steps =
				math.max(1, math.ceil((stop - start).Magnitude / math.max(1, brush.Radius * size.X / NORMAL.X * 0.3)))
			for i = 1, steps do
				local point = start:Lerp(stop, i / steps)
				Raster.stroke(pixels, before, size, point, point, brush)
			end
		else
			Raster.stroke(pixels, before, size, start, stop, brush)
		end
		mark(self, bounds)
	end
	draw(a, b)
	if brush.Mirror ~= "Off" then
		local mirrored = reflect(b, size, brush.Mirror)
		if brush.Tool == "Fill" then
			-- A single connected region can cross the axis. Don't tint it twice.
			local index = 4 * (mirrored.Y * size.X + mirrored.X)
			local original = if before then buffer.readu32(before, index) else 0
			if brush.Global or buffer.readu32(pixels, index) ~= original then
				return
			end
		end
		draw(reflect(a, size, brush.Mirror), mirrored)
	end
	if brush.Tool == "Line" and self._dirty then
		self._preview = table.clone(self._dirty)
	end
end

function Painting.Lasso(self: Painting, point: Vector2, start: boolean)
	local selection = self.Selection
	if start or not selection then
		self.Selection = { Points = { point }, Rows = {}, Offset = Vector2.zero, Base = nil }
	elseif (point - selection.Points[#selection.Points]).Magnitude >= 2 then
		table.insert(selection.Points, point)
	end
	mark(self)
end

function Painting.CloseLasso(self: Painting): boolean
	local selection = self.Selection
	if not selection then
		return false
	end
	Raster.spans(self.Image.Size, selection.Points, function(y, x0, x1)
		table.insert(selection.Rows, { y, x0, x1 })
	end)
	if #selection.Rows == 0 then
		self:Deselect()
		return false
	end
	return true
end

function Painting.Move(self: Painting, offset: Vector2)
	local selection = assert(self.Selection, "Select an area before moving it")
	local source = self.Layers[self.Active].Pixels
	if not source then
		return
	end
	local w, h = self.Image.Size.X, self.Image.Size.Y
	if not selection.Base then
		self:Begin()
		local base = copy(self.Image.Size, source)
		for _, row in selection.Rows do
			buffer.fill(base, 4 * (row[1] * w + row[2]), 0, 4 * (row[3] - row[2] + 1))
		end
		selection.Base = base
	end
	selection.Offset = offset
	local pixels = assert(self._pixels, "Move has no destination layer")
	local original = assert(self._before, "Move has no source layer")
	local background = assert(selection.Base, "Move has no background")
	buffer.copy(pixels, 0, background)
	for _, row in selection.Rows do
		local y = row[1] + offset.Y
		if y < 0 or y >= h then
			continue
		end
		for x = math.max(row[2], -offset.X), math.min(row[3], w - offset.X - 1) do
			local index = 4 * (y * w + x + offset.X)
			local pixel = buffer.readu32(original, 4 * (row[1] * w + x))
			buffer.writeu32(pixels, index, Raster.over(buffer.readu32(pixels, index), pixel))
		end
	end
	mark(self)
end

function Painting.Maximum(self: Painting): boolean
	return self.Image.Size == MAXIMUM
end

function Painting.ToggleQuality(self: Painting): boolean
	local size = if self:Maximum() then NORMAL else MAXIMUM
	local image = AssetService:CreateEditableImage({ Size = size })
	if not image then
		return false
	end
	local old = self.Image.Size
	local scale = old.X / size.X
	self:Deselect()
	for _, layer in self.Layers do
		local src = layer.Pixels
		if not src then
			continue
		end
		local dest = copy(size, nil)
		for y = 0, size.Y - 1 do
			local row = math.floor((y + 0.5) * scale) * old.X
			for x = 0, size.X - 1 do
				local pixel = buffer.readu32(src, 4 * (row + math.floor((x + 0.5) * scale)))
				buffer.writeu32(dest, 4 * (y * size.X + x), pixel)
			end
		end
		layer.Pixels = dest
	end
	self.Image:Destroy()
	self.Image = image
	self._dirty = nil
	table.clear(self._undo)
	table.clear(self._redo)
	mark(self)
	return true
end

-- Only the open page needs an EditableImage. Retain the other layer buffers and undo histories.
function Painting.Switch(self: Painting, name: string): boolean
	if self._page == name then return true end
	local page = self._pages[name]
	local size = self.Image.Size
	local image = self.Image
	if page and page.Size ~= size then
		local nextImage = AssetService:CreateEditableImage({ Size = page.Size })
		if not nextImage then return false end
		image:Destroy()
		self.Image = nextImage
	end
	self._pages[self._page] = {
		Layers = self.Layers, Active = self.Active, Size = size, Serial = self._serial,
		Undo = self._undo, Redo = self._redo,
	}
	self._page = name
	self._pages[name] = nil
	if page then
		self.Layers, self.Active, self._serial = page.Layers, page.Active, page.Serial
		self._undo, self._redo = page.Undo, page.Redo
	else
		self.Layers, self.Active, self._serial = { newLayer(1) }, 1, 1
		self._undo, self._redo = {}, {}
	end
	self._dirty = nil
	mark(self)
	self:Flush()
	return true
end

function Painting.Destroy(self: Painting)
	table.clear(self._pages)
	table.clear(self.Layers)
	table.clear(self._undo)
	table.clear(self._redo)
	self.Image:Destroy()
end

return Painting
