--!strict

local Painting = require(script.Parent.Painting)

local Pen = {}
Pen.__index = Pen

export type Pen = typeof(setmetatable({} :: {
	Color: Color3,
	Radius: number,
}, Pen))

function Pen.new(color: Color3, radius: number): Pen
	return setmetatable({ Color = color, Radius = radius }, Pen)
end

function Pen.Draw(self: Pen, painting: Painting.Painting, a: Vector2, b: Vector2)
	painting:DrawSegment(a, b, self.Radius, self.Color)
end

return Pen
