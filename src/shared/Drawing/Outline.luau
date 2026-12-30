--!strict
--!native

-- Work in cropped pixel coordinates. Marching squares follows both the outside
-- of the ink and the cutouts inside it, even for several disconnected strokes.
local Raster = require(script.Parent.Raster)
local Outline = {}
local MAX_WALLS = 10000 -- Two triangles per wall, 20,000 per EditableMesh.

-- Treat every visible pixel as ink, including a single soft airbrush dab.
local function hasInk(pixels: buffer, index: number): boolean
	return buffer.readu8(pixels, index * 4 + 3) > 0
end

-- The mesh bounds come from the ink, but the two faces use the entire crop.
-- Check just the perimeter to reject blank or padded submissions before baking.
function Outline.isCropped(pixels: buffer, size: Vector2): boolean
	local w, h = size.X, size.Y
	local function touches(start: number, step: number, count: number): boolean
		for i = 0, count - 1 do
			if hasInk(pixels, start + step * i) then return true end
		end
		return false
	end
	return touches(0, 1, w) and touches(w * (h - 1), 1, w)
		and touches(0, w, h) and touches(w - 1, w, h)
end

export type Crop = { Origin: Vector2, Size: Vector2, Grip: Vector2 }

function Outline.crop(image: EditableImage): Crop?
	local pixels = image:ReadPixelsBuffer(Vector2.zero, image.Size)
	local width, height = image.Size.X, image.Size.Y
	local left, top, right, bottom = width, height, -1, -1
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			if hasInk(pixels, y * width + x) then
				left, right = math.min(left, x), math.max(right, x)
				top, bottom = math.min(top, y), math.max(bottom, y)
			end
		end
	end
	if right < left then
		return nil
	end

	-- Start near the lower middle, snapping to ink so even a ring is held.
	local target = Vector2.new((left + right) / 2, bottom - (bottom - top) * 0.15)
	local grip, best = target, math.huge
	for y = top, bottom do
		for x = left, right do
			if hasInk(pixels, y * width + x) then
				local distance = (x - target.X)^2 + (y - target.Y)^2
				if distance < best then
					grip, best = Vector2.new(x + 0.5, y + 0.5), distance
				end
			end
		end
	end
	return {
		Origin = Vector2.new(left, top),
		Size = Vector2.new(right - left + 1, bottom - top + 1),
		Grip = grip - Vector2.new(left, top),
	}
end

-- Each segment runs with ink on its right. Diagonally touching pixels have
-- separate boundaries. The empty border closes strokes at the canvas edges.
local function trace(pixels: buffer, width: number, height: number, checkpoint: () -> ()): { [number]: number }?
	local links: { [number]: number } = {}
	local segments = 0
	local stride = width + 2
	local row = 2 * width + 1 -- Encode half-pixel coordinates as integer keys.
	local mask = buffer.create(stride * (height + 2))
	for y = 0, height - 1 do
		checkpoint()
		for x = 0, width - 1 do
			if hasInk(pixels, y * width + x) then
				buffer.writeu8(mask, (y + 1) * stride + x + 1, 1)
			end
		end
	end
	for y = 0, height do
		checkpoint()
		for x = 0, width do
			local p = y * stride + x
			local code = buffer.readu8(mask, p) + 2 * buffer.readu8(mask, p + 1)
				+ 4 * buffer.readu8(mask, p + stride + 1) + 8 * buffer.readu8(mask, p + stride)
			if code == 0 or code == 15 then
				continue
			end
			-- Bound memory before constructing a huge contour from noisy input.
			segments += if code == 5 or code == 10 then 2 else 1
			if segments > MAX_WALLS * 8 then return nil end
			local center = 2 * (y * row + x)
			local t, b, l, r = center - row, center + row, center - 1, center + 1
			if code == 1 then links[t] = l
			elseif code == 2 then links[r] = t
			elseif code == 3 then links[r] = l
			elseif code == 4 then links[b] = r
			elseif code == 5 then links[t], links[b] = l, r
			elseif code == 6 then links[b] = t
			elseif code == 7 then links[b] = l
			elseif code == 8 then links[l] = b
			elseif code == 9 then links[t] = b
			elseif code == 10 then links[r], links[l] = t, b
			elseif code == 11 then links[r] = b
			elseif code == 12 then links[l] = r
			elseif code == 13 then links[t] = r
			else links[l] = t
			end
		end
	end
	return links
end

-- A marching-squares point lies between one ink pixel and one empty pixel.
-- Only one coordinate is integral, so these are the two adjacent pixels.
local function edgePixel(pixels: buffer, size: Vector2, point: Vector2): number
	local x, y = math.floor(point.X), math.floor(point.Y)
	if x < size.X and y < size.Y and hasInk(pixels, y * size.X + x) then
		return buffer.readu32(pixels, 4 * (y * size.X + x))
	end
	x, y = math.ceil(point.X) - 1, math.ceil(point.Y) - 1
	return buffer.readu32(pixels, 4 * (y * size.X + x))
end

local function collectArcs(pixels: buffer, size: Vector2, checkpoint: () -> ()): { { Vector2 } }?
	local links = trace(pixels, size.X, size.Y, checkpoint)
	if not links then return nil end
	local row = 2 * size.X + 1
	local arcs: { { Vector2 } } = {}
	local path: { Vector2 } = {}
	local samples: { number } = {}

	-- Simplify each short arc with Douglas-Peucker. Keep subpixel accuracy
	-- without spending two triangles on every step of a diagonal stroke.
	local function emit(first: number, last: number): boolean
		local a, b = path[first], path[last]
		local line = b - a
		local squared = line:Dot(line)
		local maxError, split = 0.45^2, 0
		for i = first + 1, last - 1 do
			local delta = path[i] - a
			local t = if squared == 0 then 0 else math.clamp(delta:Dot(line) / squared, 0, 1)
			local distance = delta - line * t
			local err = distance:Dot(distance)
			if err > maxError then
				maxError, split = err, i
			end
		end
		if split > 0 then
			return emit(first, split) and emit(split, last)
		end
		if #arcs >= MAX_WALLS then return false end
		-- Keep both sides of each ink change, even on a straight edge.
		local arc = { a }
		for i = first + 1, last - 1 do
			if samples[i] ~= samples[i - 1] or samples[i] ~= samples[i + 1] then
				table.insert(arc, path[i])
			end
		end
		table.insert(arc, b)
		table.insert(arcs, arc)
		return true
	end

	for start in links do
		local key = start
		local prev = Vector2.new(-1, -1)
		table.clear(path)
		repeat
			local pt = Vector2.new(key % row, math.floor(key / row)) / 2
			table.insert(path, pt)
			samples[#path] = edgePixel(pixels, size, pt)
			-- Keep the exact bounds so the SurfaceGuis match the mesh. Limit
			-- recursion even for a single stroke covering the entire canvas.
			local bound = (prev.X ~= pt.X and (pt.X == 0 or pt.X == size.X))
				or (prev.Y ~= pt.Y and (pt.Y == 0 or pt.Y == size.Y))
			prev = pt
			if #path > 1 and (#path >= 65 or bound) then
				checkpoint()
				if not emit(1, #path) then return nil end
				samples[1] = samples[#path]
				table.clear(path)
				path[1] = pt
			end
			local nextPoint = links[key]
			links[key] = nil
			key = nextPoint
		until key == start
		table.insert(path, Vector2.new(start % row, math.floor(start / row)) / 2)
		samples[#path] = edgePixel(pixels, size, path[#path])
		checkpoint()
		if not emit(1, #path) then return nil end
	end
	return arcs
end

export type EdgeColors = { [number]: number } -- Packed RGBA to mesh color ID.

function Outline.extrude(mesh: EditableMesh, pixels: buffer, size: Vector2, depth: number, edge: Color3?): EdgeColors?
	local checkpoint = Raster.makeCheckpoint()
	local arcs = collectArcs(pixels, size, checkpoint)
	if not arcs or #arcs == 0 then return nil end
	local scale = 4 / math.max(size.X, size.Y)
	local colors: EdgeColors = {}
	local function colorId(point: Vector2): number
		local pixel = edgePixel(pixels, size, point)
		local id = colors[pixel]
		if not id then
			id = mesh:AddColor(edge or Raster.color(pixel), bit32.rshift(pixel, 24) / 255)
			colors[pixel] = id
		end
		return id
	end
	local function vertex(point: Vector2, z: number): number
		return mesh:AddVertex(Vector3.new((point.X - size.X / 2) * scale, (size.Y / 2 - point.Y) * scale, z))
	end
	local function wall(a: Vector2, b: Vector2)
		local ca, cb = colorId(a), colorId(b)
		local v1, v2 = vertex(a, depth / 2), vertex(b, depth / 2)
		local v3, v4 = vertex(b, -depth / 2), vertex(a, -depth / 2)
		mesh:SetFaceColors(mesh:AddTriangle(v1, v2, v3), { ca, cb, cb })
		mesh:SetFaceColors(mesh:AddTriangle(v1, v3, v4), { ca, cb, ca })
	end

	-- Reserve one wall per arc for the silhouette. Spread any remaining
	-- triangles evenly across color changes in noisy strokes like pencil.
	local changes = 0
	for _, arc in arcs do
		changes += #arc - 2
	end
	local budget = math.min(changes, MAX_WALLS - #arcs)
	local credit = 0
	for _, arc in arcs do
		checkpoint()
		local a = arc[1]
		for i = 2, #arc - 1 do
			credit += budget
			if credit >= changes then
				credit -= changes
				wall(a, arc[i])
				a = arc[i]
			end
		end
		wall(a, arc[#arc])
	end
	mesh:RemoveUnused()
	return colors
end

return Outline
