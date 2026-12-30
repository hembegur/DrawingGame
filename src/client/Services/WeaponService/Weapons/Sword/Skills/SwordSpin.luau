--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local move = require(ReplicatedStorage.Shared.Sword).Spin
local Animations = require(script.Parent.Parent.Parent.Animations)
local VFX = require(script.Parent.Parent.SwordVFX)

local SwordSpin = {}

function SwordSpin.play(animations: Animations.Animations?, character: Model, elapsed: number): Attachment?
	local root = character:FindFirstChild("HumanoidRootPart")
	local remaining = move.Duration - elapsed
	if remaining <= 0 or not root or not root:IsA("BasePart") then return nil end
	if animations then
		animations:Play("SwordSpin", move.Duration / move.Pulses, true)
	end
	return VFX.spin(root, remaining)
end

return SwordSpin
