--!strict
--!native

local AssetService = game:GetService("AssetService")
local Outline = require(script.Parent.Outline)
local Raster = require(script.Parent.Raster)

local Cutout = {}
local DEPTH = 0.1

-- A snapshot contains only the visible crop and the player's cosmetic choices.
export type Artwork = { Size: Vector2, Pixels: buffer }
export type Drawing = Artwork & {
	Grip: Vector2,
	Length: number,
	Angle: number,
	SideAngle: number,
	Edge: Color3?,
}

export type Item = {
	Drawing: Drawing,
	Tool: Tool,
	Handle: MeshPart,
	Mesh: EditableMesh,
	Images: { EditableImage },
	EdgeColors: Outline.EdgeColors,
}

-- Object-backed Content stays local. Bake the server copy into session-scoped
-- content so Roblox replicates the geometry and both images with the Tool.
local function content(object: EditableMesh | EditableImage, bake: boolean): Content
	local source = Content.fromObject(object)
	if not bake then return source end
	local status, result = AssetService:CreateDataModelContentAsync(source)
	assert(status == Enum.CreateContentResult.Success, tostring(status))
	return result
end

local function face(handle: MeshPart, side: Enum.NormalId, image: EditableImage, bake: boolean)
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
	drawing.ImageContent = content(image, bake)
	drawing.Parent = surface
	surface.Parent = handle
end

local function release(item: Item)
	item.Mesh:Destroy()
	for _, image in item.Images do
		image:Destroy()
	end
end

function Cutout.destroy(item: Item)
	item.Tool:Destroy()
	release(item)
end

local function fit(tool: Tool, handle: MeshPart, drawing: Drawing)
	local size = drawing.Size * (drawing.Length / math.max(drawing.Size.X, drawing.Size.Y))
	handle.Size = Vector3.new(size.X, size.Y, DEPTH)
	local offset = (drawing.Grip / drawing.Size - Vector2.new(0.5, 0.5)) * size
	-- The inverse grip turns sideways about the hand even after an in-plane rotation.
	tool.Grip = CFrame.new(offset.X, -offset.Y, 0)
		* CFrame.Angles(0, 0, math.rad(drawing.Angle))
		* CFrame.Angles(0, math.rad(drawing.SideAngle), 0)
end

local function build(drawing: Drawing, bake: boolean): (Item?, string?)
	local tool = Instance.new("Tool")
	tool.Name = "Cutout"
	tool.CanBeDropped = false
	local images: { EditableImage } = {}
	local mesh: EditableMesh? = nil
	local message = "Couldn't build the cutout. Check Mesh / Image APIs and available memory."
	local ok, result = pcall(function(): Item
		local pixels, size = drawing.Pixels, drawing.Size
		local walls = assert(AssetService:CreateEditableMesh(), "Mesh memory exhausted")
		mesh = walls
		local colors = Outline.extrude(walls, pixels, size, DEPTH, drawing.Edge)
		if not colors then
			message = "Too many edges. Simplify the drawing and try again."
			error(message)
		end
		local handle = AssetService:CreateMeshPartAsync(content(walls, bake), {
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
		fit(tool, handle, drawing)
		-- Roblox ignores vertex alpha in the opaque render pass.
		for pixel in colors do
			if bit32.rshift(pixel, 24) < 255 then
				handle.Transparency = 0.02
				break
			end
		end

		-- Back faces local +Z. Flip the opposite image so asymmetric strokes
		-- line up with the same physical edges when seen from either side.
		local w = size.X
		local flipped = buffer.create(buffer.len(pixels))
		local checkpoint = Raster.makeCheckpoint()
		for y = 0, size.Y - 1 do
			checkpoint()
			for x = 0, w - 1 do
				local rgba = buffer.readu32(pixels, 4 * (y * w + x))
				buffer.writeu32(flipped, 4 * (y * w + w - x - 1), rgba)
			end
		end
		for _, side in { Enum.NormalId.Back, Enum.NormalId.Front } do
			local image = assert(AssetService:CreateEditableImage({ Size = size }), "Image memory exhausted")
			table.insert(images, image)
			image:WritePixelsBuffer(Vector2.zero, size, if side == Enum.NormalId.Back then pixels else flipped)
			face(handle, side, image, bake)
		end
		return { Drawing = drawing, Tool = tool, Handle = handle, Images = images, Mesh = walls, EdgeColors = colors }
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

function Cutout.adjust(item: Item, length: number, angle: number, sideAngle: number, color: Color3?)
	local drawing = item.Drawing
	drawing.Length, drawing.Angle, drawing.SideAngle = length, angle, sideAngle
	fit(item.Tool, item.Handle, drawing)
	-- A swatch overrides the RGB only. Keep the drawing's alpha on every edge.
	if drawing.Edge ~= color then
		for pixel, id in item.EdgeColors do
			item.Mesh:SetColor(id, color or Raster.color(pixel))
		end
		drawing.Edge = color
	end
end

function Cutout.preview(drawing: Drawing): (Item?, string?)
	return build(drawing, false)
end

function Cutout.bakeImage(art: Artwork): Content?
	if not Outline.isCropped(art.Pixels, art.Size) then return nil end
	local image = AssetService:CreateEditableImage({ Size = art.Size })
	if not image then return nil end
	local ok, result = pcall(function()
		image:WritePixelsBuffer(Vector2.zero, art.Size, art.Pixels)
		return content(image, true)
	end)
	image:Destroy()
	if not ok then return nil end
	return result
end

function Cutout.bake(drawing: Drawing): (Tool?, string?)
	if not Outline.isCropped(drawing.Pixels, drawing.Size) then
		return nil, "Draw something first, then create the tool again."
	end
	local item, message = build(drawing, true)
	if not item then return nil, message end
	release(item)
	return item.Tool, nil
end

return Cutout
