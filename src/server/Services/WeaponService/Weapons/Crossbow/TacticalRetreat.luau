--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Effects = require(game.ServerScriptService.Server.Services.StatusEffectService)
local move = require(ReplicatedStorage.Shared.Crossbow).Retreat
local Arrow = require(script.Parent.Arrow)
local TacticalRetreat = {}

function TacticalRetreat.start(owner: Model, humanoid: Humanoid, root: BasePart, art: Content, onEnd: () -> ()): () -> ()
	local cancelBoost = Effects:SpeedBoost(humanoid, move.SpeedMultiplier, move.Duration)
	local elapsed, airborne = 0, false
	local connection: RBXScriptConnection
	local function stop()
		connection:Disconnect()
		cancelBoost()
		onEnd()
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if humanoid.Health <= 0 or humanoid:GetAttribute("StunUntil") or root.Parent ~= owner or elapsed > 10 then
			stop()
			return
		end
		if humanoid.FloorMaterial == Enum.Material.Air then
			airborne = true
		elseif airborne and elapsed > 0.15 and root.AssemblyLinearVelocity.Y < 5 then
			connection:Disconnect()
			onEnd()
			local forward = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			if forward.Magnitude < 0.01 then return end
			for i = -1, 1 do
				local direction = CFrame.Angles(0, math.rad(i * move.Spread), 0) * forward.Unit
				Arrow.fire(owner, root.Position, direction, move.Damage, art)
			end
			ReplicatedStorage.SwordAction:FireAllClients("Volley", owner)
		elseif not airborne and elapsed > 1 then
			stop()
		end
	end)
	return stop
end

return TacticalRetreat
