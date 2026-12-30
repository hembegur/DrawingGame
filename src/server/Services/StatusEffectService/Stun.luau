--!strict

local Stun = {}
Stun.__index = Stun

export type Stun = typeof(setmetatable({} :: {
	Until: number,
	JumpPower: number,
	JumpHeight: number,
	Head: BasePart?,
}, Stun))

function Stun.new(humanoid: Humanoid): Stun
	local head = humanoid.Parent and humanoid.Parent:FindFirstChild("Head")
	local headPart = if head and head:IsA("BasePart") then head else nil
	if headPart then headPart:AddTag("StunnedHead") end
	local self = setmetatable({
		Until = 0,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
		Head = headPart,
	}, Stun)
	humanoid.Jump = false
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	local root = humanoid.RootPart
	if root and not root.Anchored then
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(0, velocity.Y), 0)
	end
	return self
end

function Stun.Destroy(self: Stun, humanoid: Humanoid)
	if self.Head then self.Head:RemoveTag("StunnedHead") end
	humanoid.JumpPower = self.JumpPower
	humanoid.JumpHeight = self.JumpHeight
	humanoid:SetAttribute("StunUntil", nil)
end

return Stun
