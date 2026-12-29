--!strict

local AssetService = game:GetService("AssetService")
local Outline = require(script.Parent.Outline)
local Raster = require(script.Parent.Raster)

local Cutout = {}
local DEPTH = 0.1

export type Item = {
	Tool: Tool,
	Handle: MeshPart,
	Mesh: EditableMesh,
	Images: { EditableImage },
	EdgeColors: Outline.EdgeColors,
	EdgeOverride: Color3?,
}

local function face(handle: MeshPart, side: Enum.NormalId, image: EditableImage)
	local surface = Instance.new("SurfaceGui")
	surface.Name = side.Name
	surface.Face = side
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = image.Size
	surface.LightInfluence = 0
	local drawing = Instance.new("ImageLabel")
	drawing.Name = "Drawing"
	drawing.BackgroundTransparency = 1
	drawing.Size = UDim2.fromScale(1, 1)
	drawing.ImageContent = Content.fromObject(image)
	drawing.Parent = surface
	surface.Parent = handle
end

function Cutout.destroy(item: Item)
	item.Tool:Destroy()
	item.Mesh:Destroy()
	for _, image in item.Images do
		image:Destroy()
	end
end

function Cutout.create(source: EditableImage, crop: Outline.Crop): (Item?, string?)
	local tool = Instance.new("Tool")
	tool.Name = "Cutout"
	tool.CanBeDropped = false
	local images: { EditableImage } = {}
	local mesh: EditableMesh? = nil
	local message = "Couldn't build the cutout. Check Mesh / Image APIs and available memory."
	local ok, result = pcall(function(): Item
		local pixels = source:ReadPixelsBuffer(crop.Origin, crop.Size)
		local walls = assert(AssetService:CreateEditableMesh(), "Mesh memory exhausted")
		mesh = walls
		local colors = Outline.extrude(walls, pixels, crop.Size, DEPTH)
		if not colors then
			message = "Too many edges. Simplify the drawing and try again."
			error(message)
		end
		local handle = AssetService:CreateMeshPartAsync(Content.fromObject(walls), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
		handle.Name = "Handle"
		handle.Parent = tool
		handle.Anchored = false
		handle.Massless = true
		handle.CanCollide = false
		handle.CanTouch = false
		handle.CanQuery = false
		handle.Material = Enum.Material.SmoothPlastic
		handle.Color = Color3.new(1, 1, 1)
		-- Roblox ignores vertex alpha in the opaque render pass.
		for pixel in colors do
			if bit32.rshift(pixel, 24) < 255 then
				handle.Transparency = 0.02
				break
			end
		end

		-- Back faces local +Z. Flip the opposite image so asymmetric strokes
		-- line up with the same physical edges when seen from either side.
		local w = crop.Size.X
		local flipped = buffer.create(buffer.len(pixels))
		for y = 0, crop.Size.Y - 1 do
			for x = 0, w - 1 do
				local rgba = buffer.readu32(pixels, 4 * (y * w + x))
				buffer.writeu32(flipped, 4 * (y * w + w - x - 1), rgba)
			end
		end
		for _, side in { Enum.NormalId.Back, Enum.NormalId.Front } do
			local image = assert(AssetService:CreateEditableImage({ Size = crop.Size }), "Image memory exhausted")
			table.insert(images, image)
			image:WritePixelsBuffer(Vector2.zero, crop.Size, if side == Enum.NormalId.Back then pixels else flipped)
			face(handle, side, image)
		end
		return { Tool = tool, Handle = handle, Images = images, Mesh = walls, EdgeColors = colors, EdgeOverride = nil }
	end)
	if not ok then
		tool:Destroy()
		if mesh then
			mesh:Destroy()
		end
		for _, image in images do
			image:Destroy()
		end
		warn(result)
		return nil, message
	end
	return result, nil
end

function Cutout.adjust(item: Item, crop: Outline.Crop, length: number, angle: number, sideAngle: number, color: Color3?)
	local size = crop.Size * (length / math.max(crop.Size.X, crop.Size.Y))
	item.Handle.Size = Vector3.new(size.X, size.Y, DEPTH)
	-- A swatch overrides the RGB only. Keep the drawing's alpha on every edge.
	if item.EdgeOverride ~= color then
		for pixel, id in item.EdgeColors do
			item.Mesh:SetColor(id, color or Raster.color(pixel))
		end
		item.EdgeOverride = color
	end
	local offset = (crop.Grip / crop.Size - Vector2.new(0.5, 0.5)) * size
	-- The handle uses the inverse grip, so the sideways turn stays about
	-- the hand's up axis even after rotating the drawing in its own plane.
	item.Tool.Grip = CFrame.new(offset.X, -offset.Y, 0)
		* CFrame.Angles(0, 0, math.rad(angle))
		* CFrame.Angles(0, math.rad(sideAngle), 0)
end

return Cutout
