--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local move = require(ReplicatedStorage.Shared.Sword).M1
local Animations = require(script.Parent.Parent.Animations)
local VFX = require(script.Parent.Parent.SwordVFX)

local Strike = {}

function Strike.play(animations: Animations.Animations?, character: Model, elapsed: number)
	if elapsed >= move.Cooldown then return end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return end
	if animations then
		animations:Play("SlashAnim", move.Cooldown)
	end
	-- The crescent is on the leading edge of the texture, ahead of its pivot.
	local offset = CFrame.new(0, 0, -move.Box.Z / 4) * CFrame.Angles(0, 0, -0.4)
	VFX.swing(offset, root)
end

return Strike
