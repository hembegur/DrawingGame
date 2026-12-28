--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Application = require(ReplicatedStorage.Shared.Framework.Application)
local SwordController = require(script.Parent.Controllers.SwordController)
local DrawService = require(script.Parent.Services.DrawService)

local sword = SwordController.new()
local app = Application.start({
	sword,
	DrawService.new(sword),
})

script.Destroying:Connect(function()
	app:Destroy()
end)
