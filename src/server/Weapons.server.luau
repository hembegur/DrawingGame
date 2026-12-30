--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Application = require(ReplicatedStorage.Shared.Framework.Application)
local StatusEffectService = require(script.Parent.Services.StatusEffectService)
local WeaponService = require(script.Parent.Services.WeaponService)

-- The round bootstrap is disabled. Weapons also run in free practice.
local app = Application.start({ StatusEffectService, WeaponService.new() })

game:BindToClose(function()
	app:Destroy()
end)
