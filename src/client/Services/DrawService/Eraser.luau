--!strict

local Painting = require(script.Parent.Painting)

local Eraser = {}
Eraser.__index = Eraser

export type Eraser = typeof(setmetatable({} :: {
	Radius: number,
}, Eraser))

function Eraser.new(radius: number): Eraser
	return setmetatable({ Radius = radius }, Eraser)
end

function Eraser.Draw(self: Eraser, painting: Painting.Painting, a: Vector2, b: Vector2)
	painting:DrawSegment(a, b, self.Radius, nil)
end

return Eraser
