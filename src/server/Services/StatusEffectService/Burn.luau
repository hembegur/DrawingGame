--!strict

local Burn = {}
Burn.__index = Burn

export type Burn = typeof(setmetatable({} :: {
	Stacks: number,
	NextTick: number,
}, Burn))

function Burn.new(): Burn
	return setmetatable({ Stacks = 0, NextTick = workspace:GetServerTimeNow() + 1 }, Burn)
end

function Burn.Add(self: Burn, humanoid: Humanoid, stacks: number)
	self.Stacks = math.min(20, self.Stacks + stacks)
	humanoid:SetAttribute("BurnStacks", self.Stacks)
end

function Burn.Update(self: Burn, humanoid: Humanoid, now: number)
	while now >= self.NextTick and self.Stacks > 0 and humanoid.Health > 0 do
		self.NextTick += 1
		self.Stacks -= 1
		humanoid:SetAttribute("BurnStacks", if self.Stacks > 0 then self.Stacks else nil)
		humanoid:TakeDamage(1)
	end
end

return Burn
