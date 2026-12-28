--!strict

local AssetService = game:GetService("AssetService")

local Painting = {}
Painting.__index = Painting

-- Each snapshot is 1.69 MiB at full resolution. Undo and redo share this limit.
local HISTORY_LIMIT = 6
local SIZE = Vector2.new(768, 576)

export type Painting = typeof(setmetatable({} :: {
	Image: EditableImage,
	_undo: { buffer },
	_redo: { buffer },
}, Painting))

function Painting.new(): Painting
	local image = AssetService:CreateEditableImage({ Size = SIZE })
		or AssetService:CreateEditableImage({ Size = SIZE / 2 })
	assert(image, "Not enough memory to create the drawing canvas")

	return setmetatable({
		Image = image,
		_undo = {} :: { buffer },
		_redo = {} :: { buffer },
	}, Painting)
end

function Painting.BeginStroke(self: Painting)
	table.clear(self._redo)
	if #self._undo == HISTORY_LIMIT then
		table.remove(self._undo, 1)
	end
	table.insert(self._undo, self.Image:ReadPixelsBuffer(Vector2.zero, self.Image.Size))
end

-- A nil color removes ink, revealing the paper beneath the transparent image.
function Painting.DrawSegment(self: Painting, a: Vector2, b: Vector2, radius: number, color: Color3?)
	local scale = self.Image.Size.X / SIZE.X
	local pixels = math.max(1, math.round(radius * scale))
	local steps = math.max(1, math.ceil((b - a).Magnitude / math.max(1, pixels * 0.45)))
	local mode = if color then Enum.ImageCombineType.BlendSourceOver else Enum.ImageCombineType.Overwrite

	-- The preceding segment already stamped a. A tap has a == b and still makes a dot.
	for i = 1, steps do
		local point = a:Lerp(b, i / steps)
		self.Image:DrawCircle(point, pixels, color or Color3.new(), if color then 0 else 1, mode)
	end
end

function Painting.Clear(self: Painting)
	self:BeginStroke()
	self.Image:DrawRectangle(Vector2.zero, self.Image.Size, Color3.new(), 1, Enum.ImageCombineType.Overwrite)
end

local function restore(image: EditableImage, from: { buffer }, to: { buffer })
	local snapshot = table.remove(from)
	if snapshot then
		table.insert(to, image:ReadPixelsBuffer(Vector2.zero, image.Size))
		image:WritePixelsBuffer(Vector2.zero, image.Size, snapshot)
	end
end

function Painting.Undo(self: Painting)
	restore(self.Image, self._undo, self._redo)
end

function Painting.Redo(self: Painting)
	restore(self.Image, self._redo, self._undo)
end

function Painting.CanUndo(self: Painting): boolean
	return #self._undo > 0
end

function Painting.CanRedo(self: Painting): boolean
	return #self._redo > 0
end

function Painting.Destroy(self: Painting)
	table.clear(self._undo)
	table.clear(self._redo)
	self.Image:Destroy()
end

return Painting
