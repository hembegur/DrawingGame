--!strict

local Crossbow = {
	Recovery = 0.2,
	Shoot = {
		Name = "Shoot",
		Cooldown = 0.6,
		Damage = 12,
		Speed = 150,
		Range = 180,
	},
	Retreat = {
		Name = "Tactical Retreat",
		Cooldown = 6,
		JumpVelocity = 58,
		SpeedMultiplier = 1.5,
		Duration = 2,
		Spread = 15,
		Damage = 6,
	},
	Trap = {
		Name = "Bear Trap",
		Cooldown = 8,
		Damage = 8,
		Stun = 2,
		HideAfter = 1,
		Lifetime = 30,
	},
}

Crossbow.Moves = table.freeze({
	Shoot = Crossbow.Shoot,
	Retreat = Crossbow.Retreat,
	Trap = Crossbow.Trap,
} :: { [string]: { Name: string, Cooldown: number } })

return table.freeze(Crossbow)
