--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Application = require(ReplicatedStorage.Shared.Framework.Application)
local WeaponService = require(script.Parent.Services.WeaponService)

-- The round bootstrap is disabled. Weapons also run in free practice.
local app = Application.start({ WeaponService.new() })

game:BindToClose(function()
	app:Destroy()
end)
