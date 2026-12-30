--!strict

local Animations = require(script.Parent.Parent.Parent.Animations)
local VFX = require(script.Parent.Parent.SwordVFX)

local FocusedSlash = {}

function FocusedSlash.play(animations: Animations.Animations?, origin: CFrame, length: number, elapsed: number)
	if animations then
		animations:Play("FocusedSlashAnim")
	end
	local vertical = origin * CFrame.Angles(0, 0, math.pi / 2)
	VFX.swing(vertical * CFrame.new(0, 0, -2))
	VFX.focusedSlash(vertical, length, elapsed)
end

return FocusedSlash
