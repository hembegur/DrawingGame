--!strict

-- Work in cropped pixel coordinates. Marching squares follows both the outside
-- of the ink and the cutouts inside it, even for several disconnected strokes.
local Outline = {}

-- Treat every visible pixel as ink, including a single soft airbrush dab.
local function hasInk(pixels: buffer, index: number): boolean
	return buffer.readu8(pixels, index * 4 + 3) > 0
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
local function trace(pixels: buffer, width: number, height: number): { [number]: number }
	local links: { [number]: number } = {}
	local stride = width + 2
	local row = 2 * width + 1 -- Encode half-pixel coordinates as integer keys.
	local mask = buffer.create(stride * (height + 2))
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			if hasInk(pixels, y * width + x) then
				buffer.writeu8(mask, (y + 1) * stride + x + 1, 1)
			end
		end
	end
	for y = 0, height do
		for x = 0, width do
			local p = y * stride + x
			local code = buffer.readu8(mask, p) + 2 * buffer.readu8(mask, p + 1)
				+ 4 * buffer.readu8(mask, p + stride + 1) + 8 * buffer.readu8(mask, p + stride)
			if code == 0 or code == 15 then
				continue
			end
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

function Outline.extrude(mesh: EditableMesh, pixels: buffer, size: Vector2, depth: number): boolean
	local links = trace(pixels, size.X, size.Y)
	local scale = 4 / math.max(size.X, size.Y)
	local row = 2 * size.X + 1
	local walls = 0
	local path: { Vector2 } = {}
	local function vertex(point: Vector2, z: number): number
		return mesh:AddVertex(Vector3.new((point.X - size.X / 2) * scale, (size.Y / 2 - point.Y) * scale, z))
	end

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
		walls += 1
		if walls > 10000 then -- Two triangles per wall, 20,000 per EditableMesh.
			return false
		end
		local v1, v2 = vertex(a, depth / 2), vertex(b, depth / 2)
		local v3, v4 = vertex(b, -depth / 2), vertex(a, -depth / 2)
		mesh:AddTriangle(v1, v2, v3)
		mesh:AddTriangle(v1, v3, v4)
		return true
	end

	for start in links do
		local key = start
		local prev = Vector2.new(-1, -1)
		table.clear(path)
		repeat
			local pt = Vector2.new(key % row, math.floor(key / row)) / 2
			table.insert(path, pt)
			-- Keep the exact bounds so the SurfaceGuis match the mesh. Limit
			-- recursion even for a single stroke covering the entire canvas.
			local bound = (prev.X ~= pt.X and (pt.X == 0 or pt.X == size.X))
				or (prev.Y ~= pt.Y and (pt.Y == 0 or pt.Y == size.Y))
			prev = pt
			if #path > 1 and (#path >= 65 or bound) then
				if not emit(1, #path) then return false end
				table.clear(path)
				path[1] = pt
			end
			local nextPoint = links[key]
			links[key] = nil
			key = nextPoint
		until key == start
		table.insert(path, Vector2.new(start % row, math.floor(start / row)) / 2)
		if not emit(1, #path) then return false end
	end
	return walls > 0
end

return Outline
