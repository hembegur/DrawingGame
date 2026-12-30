--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Effects = require(game.ServerScriptService.Server.Services.StatusEffectService)
local move = require(ReplicatedStorage.Shared.Crossbow).Trap
local template = ReplicatedStorage.Models.Crossbow.Trap
local BearTrap = {}

function BearTrap.place(owner: Model, root: BasePart, art: Content): (() -> ())?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { owner }
	params.RespectCanCollide = true
	local forward = root.CFrame.LookVector * 3
	if workspace:Raycast(root.Position, forward, params) then return nil end
	local ground = workspace:Raycast(root.Position + forward, -Vector3.yAxis * 8, params)
	if not ground or ground.Normal.Y < 0.6 then return nil end

	local trap = template:Clone()
	trap.Back.Drawing.ImageContent = art
	local frame = CFrame.lookAt(ground.Position, ground.Position + ground.Normal, root.CFrame.LookVector)
	trap.CFrame = frame * CFrame.Angles(0, math.pi, 0) + ground.Normal * 0.04
	trap.Parent = workspace
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = { owner }
	local size = Vector3.new(trap.Size.X, trap.Size.Y, 1.5)
	local box = trap.CFrame + ground.Normal * size.Z / 2
	local connection: RBXScriptConnection
	local function remove()
		connection:Disconnect()
		trap:Destroy()
	end
	local elapsed, lastCheck = 0, -1
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= move.Lifetime or not trap.Parent or not owner.Parent then
			remove()
			return
		end
		if elapsed >= move.HideAfter and trap.Back.Enabled then trap.Back.Enabled = false end
		if elapsed - lastCheck < 0.05 then return end
		lastCheck = elapsed
		for _, part in workspace:GetPartBoundsInBox(box, size, overlap) do
			local model = part.Parent
			local target = model and model:FindFirstChildOfClass("Humanoid")
			if not target or target.Health <= 0 then continue end
			local hit = workspace:Raycast(box.Position, part.Position - box.Position, params)
			if hit and model and not hit.Instance:IsDescendantOf(model) then continue end
			remove()
			target:TakeDamage(move.Damage)
			Effects:Stun(target, move.Stun)
			return
		end
	end)
	return remove
end

return BearTrap
