--!strict

-- Straight-alpha RGBA, in the same byte order as EditableImage.
local Raster = {}

export type Brush = {
	Tool: string,
	Radius: number,
	Color: Color3,
	Transparency: number,
	Square: boolean,
	Global: boolean,
	Mirror: string,
	Stamp: string,
}

function Raster.color(pixel: number): Color3
	return Color3.fromRGB(bit32.extract(pixel, 0, 8), bit32.extract(pixel, 8, 8), bit32.extract(pixel, 16, 8))
end

local function pack(color: Color3, alpha: number): number
	return math.round(color.R * 255)
		+ math.round(color.G * 255) * 256
		+ math.round(color.B * 255) * 65536
		+ alpha * 16777216
end

function Raster.over(bottom: number, top: number): number
	local alpha = bit32.rshift(top, 24)
	if alpha == 0 then
		return bottom
	end
	if alpha == 255 or bottom < 16777216 then
		return top
	end
	local rest = (1 - alpha / 255) * bit32.rshift(bottom, 24)
	local total = alpha + rest
	local r = math.round((bit32.band(top, 255) * alpha + bit32.band(bottom, 255) * rest) / total)
	local g = math.round((bit32.extract(top, 8, 8) * alpha + bit32.extract(bottom, 8, 8) * rest) / total)
	local b = math.round((bit32.extract(top, 16, 8) * alpha + bit32.extract(bottom, 16, 8) * rest) / total)
	return r + g * 256 + b * 65536 + math.round(total) * 16777216
end

-- Scan each row of a closed polygon, pairing the crossings (even-odd rule).
function Raster.spans(size: Vector2, points: { Vector2 }, visit: (number, number, number) -> ())
	if #points < 3 then
		return
	end
	local low, high = size.Y, 0
	for _, point in points do
		low = math.min(low, point.Y)
		high = math.max(high, point.Y)
	end
	local crossings: { number } = {}
	for y = math.max(0, math.ceil(low)), math.min(size.Y - 1, math.floor(high)) do
		table.clear(crossings)
		local a = points[#points]
		for _, b in points do
			if (a.Y > y) ~= (b.Y > y) then
				table.insert(crossings, a.X + (y - a.Y) * (b.X - a.X) / (b.Y - a.Y))
			end
			a = b
		end
		table.sort(crossings)
		for i = 1, #crossings - 1, 2 do
			local x0 = math.max(0, math.ceil(crossings[i]))
			local x1 = math.min(size.X - 1, math.floor(crossings[i + 1]))
			if x0 <= x1 then
				visit(y, x0, x1)
			end
		end
	end
end

local function stamp(center: Vector2, radius: number, shape: string): { Vector2 }
	local points = {}
	if shape == "Bolt" then
		for _, p in
			{
				Vector2.new(0.6, -1),
				Vector2.new(-0.7, 0.15),
				Vector2.new(-0.1, 0.15),
				Vector2.new(-0.55, 1),
				Vector2.new(0.75, -0.22),
				Vector2.new(0.12, -0.22),
			}
		do
			table.insert(points, center + p * radius)
		end
	elseif shape == "Heart" then
		for i = 0, 63 do
			local t = i * math.pi / 32
			local y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
			table.insert(points, center + Vector2.new(math.sin(t) ^ 3, -(y + 2) / 16) * radius)
		end
	else
		for i = 0, 9 do
			local t = i * math.pi / 5
			table.insert(
				points,
				center + Vector2.new(math.sin(t), -math.cos(t)) * radius * (if i % 2 == 0 then 1 else 0.45)
			)
		end
	end
	return points
end

-- Solid strokes sample the pre-stroke layer, so overlaps within one gesture
-- don't darken translucent ink. The airbrush deliberately accumulates dabs.
function Raster.stroke(pixels: buffer, before: buffer?, size: Vector2, a: Vector2, b: Vector2, brush: Brush)
	local tool = brush.Tool
	local radius = math.max(1, brush.Radius * size.X / 768)
	local opacity = math.round((1 - brush.Transparency) * 255)
	local rgb = pack(brush.Color, 0)
	local function paint(index: number, alpha: number)
		local base = if before then buffer.readu32(before, index) else 0
		if tool == "Eraser" then
			local left = math.round(bit32.rshift(base, 24) * (1 - alpha / 255))
			buffer.writeu32(pixels, index, if left == 0 then 0 else bit32.band(base, 0xffffff) + left * 16777216)
		else
			if tool == "Airbrush" then
				base = buffer.readu32(pixels, index)
			end
			buffer.writeu32(pixels, index, Raster.over(base, rgb + alpha * 16777216))
		end
	end
	if tool == "Stamp" then
		Raster.spans(size, stamp(b, radius * 3, brush.Stamp), function(y, first, last)
			for x = first, last do
				paint(4 * (y * size.X + x), opacity)
			end
		end)
		return
	end

	local dx, dy = b.X - a.X, b.Y - a.Y
	local squared = dx * dx + dy * dy
	local square = tool == "Line" and brush.Square
	local padding = if square then radius * 1.42 else radius
	local cap = if square and squared > 0 then radius / math.sqrt(squared) else 0
	local left = math.max(0, math.ceil(math.min(a.X, b.X) - padding))
	local right = math.min(size.X - 1, math.floor(math.max(a.X, b.X) + padding))
	for y = math.max(0, math.ceil(math.min(a.Y, b.Y) - padding)), math.min(size.Y - 1, math.floor(math.max(a.Y, b.Y) + padding)) do
		local v = y - a.Y
		local first, last = left, right
		-- Limit long diagonal lines to a narrow band around the segment.
		if dy ~= 0 then
			local center = a.X + v * dx / dy
			local spread = radius * math.sqrt(squared) / math.abs(dy)
			first = math.max(first, math.ceil(center - spread))
			last = math.min(last, math.floor(center + spread))
		end
		for x = first, last do
			local u = x - a.X
			local t = if squared > 0 then (u * dx + v * dy) / squared else 0
			if square then
				if t < -cap or t > 1 + cap then
					continue
				end
			else
				t = math.clamp(t, 0, 1)
			end
			local d2 = if square and squared == 0 then math.max(u * u, v * v) else (u - t * dx) ^ 2 + (v - t * dy) ^ 2
			if d2 > radius * radius then
				continue
			end
			local alpha = opacity
			if tool == "Airbrush" then
				alpha = math.round(alpha * 0.32 * (1 - d2 / (radius * radius)) ^ 2)
			elseif tool == "Pencil" then
				-- Fixed paper grain keeps the texture stable as samples overlap.
				local grain = math.noise(x * 0.73, y * 0.73, 0.57)
				alpha = math.round(alpha * math.clamp(0.76 + grain, 0.18, 1))
			end
			paint(4 * (y * size.X + x), alpha)
		end
	end
end

-- Flood horizontal runs instead of queuing a node for every pixel.
function Raster.fill(pixels: buffer, size: Vector2, point: Vector2, brush: Brush): boolean
	local width = size.X
	local seed = point.Y * width + point.X
	local target = buffer.readu32(pixels, seed * 4)
	local replacement = Raster.over(target, pack(brush.Color, math.round((1 - brush.Transparency) * 255)))
	if target == replacement then
		return false
	end
	local function matches(i: number): boolean
		return buffer.readu32(pixels, i * 4) == target
	end
	if brush.Global then
		for i = 0, width * size.Y - 1 do
			if matches(i) then
				buffer.writeu32(pixels, i * 4, replacement)
			end
		end
	else
		local stack = { seed }
		while #stack > 0 do
			local i = table.remove(stack) :: number
			if not matches(i) then
				continue
			end
			local stop = i - i % width + width
			while i > stop - width and matches(i - 1) do
				i -= 1
			end
			local above, below = false, false
			while i < stop and matches(i) do
				buffer.writeu32(pixels, i * 4, replacement)
				local up = i >= width and matches(i - width)
				local down = i + width < width * size.Y and matches(i + width)
				if up and not above then
					table.insert(stack, i - width)
				end
				if down and not below then
					table.insert(stack, i + width)
				end
				above, below = up, down
				i += 1
			end
		end
	end
	return true
end

return Raster
