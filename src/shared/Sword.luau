--!strict

-- The first moveset is free. Artwork size and grip are purely cosmetic.
local Sword = {
	Recovery = 0.2,
	M1 = {
		Name = "Strike",
		Damage = 10,
		Cooldown = 0.5,
		Duration = 0.5,
		Box = Vector3.new(6, 5, 6),
	},
	Spin = {
		Name = "Sword Spin",
		Damage = 1,
		Cooldown = 6,
		Duration = 1.5,
		Pulses = 15,
		Rotations = -30,
		Radius = 12,
		SpeedMultiplier = 2,
	},
	Slash = {
		Name = "Focused Slash",
		Damage = 10,
		Cooldown = 4,
		Speed = 72,
		Range = 72,
		Width = 2,
		Height = 6,
	},
}

-- Both the server cooldown gate and the HUD use the same move definitions.
Sword.Moves = table.freeze({
	M1 = Sword.M1,
	Spin = Sword.Spin,
	Slash = Sword.Slash,
} :: { [string]: { Name: string, Cooldown: number } })

return table.freeze(Sword)
