--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local move = require(ReplicatedStorage.Shared.Sword).Slash
local Animations = require(script.Parent.Parent.Animations)
local VFX = require(script.Parent.Parent.SwordVFX)

local FocusedSlash = {}

function FocusedSlash.play(animations: Animations.Animations?, origin: CFrame, length: number, elapsed: number)
	if animations then
		animations:Play("FocusedSlashAnim")
	end
	VFX.swing(origin * CFrame.new(0, 0, -2) * CFrame.Angles(0, 0, 0.16))
	VFX.focusedSlash(origin, length, elapsed, move.Speed)
end

return FocusedSlash
