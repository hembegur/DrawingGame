--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Application = require(ReplicatedStorage.Shared.Framework.Application)
local RoundService = require(script.Parent.Services.RoundService)

local rounds = RoundService.new(ReplicatedStorage.Shared)
local app = Application.start({ rounds })

game:BindToClose(function()
	app:Destroy()
end)
