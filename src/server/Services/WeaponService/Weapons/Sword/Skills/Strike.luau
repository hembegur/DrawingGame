--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local move = require(ReplicatedStorage.Shared.Sword).M1
local Hits = require(script.Parent.Parent.Hits)

local Strike = {}

function Strike.cast(character: Model, origin: CFrame)
	local frame = origin * CFrame.new(0, 0, -move.Box.Z / 2)
	Hits.pulse(character, origin.Position, frame, move.Box, move.Damage)
end

return Strike
