--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local move = require(ReplicatedStorage.Shared.Crossbow).Shoot
local template = ReplicatedStorage.Models.Crossbow.Arrow
local Arrow = {}

function Arrow.fire(owner: Model, origin: Vector3, direction: Vector3, damage: number, art: Content)
	local arrow = template:Clone()
	arrow.Front.Drawing.ImageContent = art
	arrow.Back.Drawing.ImageContent = art
	-- The supplied default decal points down. The sketchbook asks players to draw upward.
	if art == ReplicatedStorage.Models.Crossbow.DefaultArrow.ColorMapContent then
		arrow.Front.Drawing.Rotation = 180
		arrow.Back.Drawing.Rotation = 180
	end
	local frame = CFrame.lookAlong(origin, direction)
	local tilt = CFrame.Angles(-math.pi / 2, 0, 0)
	arrow.CFrame = frame * tilt
	arrow.Parent = workspace

	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { owner }
	local distance = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		local step = math.min(dt * move.Speed, move.Range - distance)
		local start = origin + direction * distance
		-- Sweep the entire step, including the first frame and the last partial step.
		while true do
			local hit = workspace:Raycast(start, direction * step, params)
			if not hit then break end
			local model = hit.Instance:FindFirstAncestorOfClass("Model")
			local target = model and model:FindFirstChildOfClass("Humanoid")
			if target or hit.Instance.CanCollide then
				if target and target.Health > 0 then target:TakeDamage(damage) end
				connection:Disconnect()
				arrow:Destroy()
				return
			end
			params:AddToFilter(hit.Instance)
		end
		distance += step
		if distance >= move.Range or not owner.Parent or not arrow.Parent then
			connection:Disconnect()
			arrow:Destroy()
			return
		end
		arrow.CFrame = (frame + direction * distance) * tilt
	end)
end

return Arrow
