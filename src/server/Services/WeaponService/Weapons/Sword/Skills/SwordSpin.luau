--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Effects = require(game.ServerScriptService.Server.Services.StatusEffectService)
local Sword = require(ReplicatedStorage.Shared.Sword)
local Hits = require(script.Parent.Parent.Hits)

local SwordSpin = {}

function SwordSpin.start(character: Model, tool: Tool, humanoid: Humanoid, root: BasePart, onEnd: () -> ()): () -> ()
	local move = Sword.Spin
	local rotate = humanoid.AutoRotate
	local cancelBoost = Effects:SpeedBoost(humanoid, move.SpeedMultiplier, move.Duration)
	humanoid.AutoRotate = false
	local attachment = Instance.new("Attachment")
	attachment.Name = "SpinAxis"
	attachment.Parent = root

	local active = true
	local death: RBXScriptConnection
	local function stop()
		if not active then
			return
		end
		active = false
		death:Disconnect()
		attachment:Destroy()
		if root.Parent then
			root.AssemblyAngularVelocity *= Vector3.new(1, 0, 1)
		end
		cancelBoost()
		humanoid.AutoRotate = rotate
		onEnd()
	end
	death = humanoid.Died:Connect(stop)
	task.delay(move.Duration, stop)
	for index = 0, move.Pulses - 1 do
		task.delay(index * move.Duration / move.Pulses, function()
			if not active then
				return
			end
			if tool.Parent ~= character or humanoid.Health <= 0 or not root.Parent then
				stop()
				return
			end
			Hits.pulse(character, root.Position, move.Radius, move.Damage)
		end)
	end
	return stop
end

return SwordSpin
