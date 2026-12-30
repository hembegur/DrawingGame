--!strict

local SpeedBoost = {}
SpeedBoost.__index = SpeedBoost

export type Boost = { Until: number, Multiplier: number }
export type SpeedBoost = typeof(setmetatable({} :: {
	Base: number,
	Boosts: { [Boost]: boolean },
}, SpeedBoost))

function SpeedBoost.new(humanoid: Humanoid): SpeedBoost
	return setmetatable({ Base = humanoid.WalkSpeed, Boosts = {} }, SpeedBoost)
end

-- A stun takes priority. Independent boosts expire separately and never multiply each other.
function SpeedBoost.Update(self: SpeedBoost, humanoid: Humanoid, now: number, stunned: boolean): boolean
	local multiplier, latest = 1, 0
	for boost in self.Boosts do
		if now >= boost.Until then
			self.Boosts[boost] = nil
		else
			multiplier = math.max(multiplier, boost.Multiplier)
			latest = math.max(latest, boost.Until)
		end
	end
	local speed = if stunned then 0 else self.Base * multiplier
	if humanoid.WalkSpeed ~= speed then humanoid.WalkSpeed = speed end
	local expires = if latest > 0 then latest else nil
	if humanoid:GetAttribute("SpeedBoostUntil") ~= expires then
		humanoid:SetAttribute("SpeedBoostUntil", expires)
	end
	return stunned or latest > 0
end

return SpeedBoost
