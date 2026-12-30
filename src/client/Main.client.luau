--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Application = require(ReplicatedStorage.Shared.Framework.Application)
local StatusEffectService = require(script.Parent.Services.StatusEffectService)
local WeaponService = require(script.Parent.Services.WeaponService)
local DrawService = require(script.Parent.Services.DrawService)

local weapons = WeaponService.new()
local app = Application.start({
	StatusEffectService,
	weapons,
	DrawService.new(weapons),
})

script.Destroying:Connect(function()
	app:Destroy()
end)
