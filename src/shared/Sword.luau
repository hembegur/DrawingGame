--!strict

-- The first moveset is free. Artwork size and grip are purely cosmetic.
local Sword = {
	Recovery = 0.2,
	M1 = {
		Name = "Strike",
		Damage = 10,
		Cooldown = 0.45,
		Box = Vector3.new(6, 5, 6),
		AnimationId = "",
	},
	Spin = {
		Name = "Sword Spin",
		Damage = 8,
		Cooldown = 6,
		Duration = 2,
		Pulses = 3,
		Radius = 7,
		SpeedMultiplier = 1.5,
		AnimationId = "",
	},
	Slash = {
		Name = "Focused Slash",
		Damage = 20,
		Cooldown = 4,
		Speed = 72,
		Range = 72,
		Width = 8,
		Height = 4,
		AnimationId = "",
	},
}

-- Both the server cooldown gate and the HUD use the same move definitions.
Sword.Moves = table.freeze({
	M1 = Sword.M1,
	Spin = Sword.Spin,
	Slash = Sword.Slash,
} :: { [string]: { Name: string, Cooldown: number } })

return table.freeze(Sword)
