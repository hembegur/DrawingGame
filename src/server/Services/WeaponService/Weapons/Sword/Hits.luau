--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- EZ-Hitbox 4 reads this once at require time.
if not ReplicatedStorage:FindFirstChild("HitboxSettings") then
	local settings = Instance.new("Folder")
	settings.Name = "HitboxSettings"
	local debugFlag = Instance.new("BoolValue")
	debugFlag.Name = "Debug"
	debugFlag.Parent = settings
	settings.Parent = ReplicatedStorage
end
local Hitbox = require(ReplicatedStorage.Packages.Hitbox)

local Hits = { new = Hitbox.new }

-- Pierce characters and accessories, but stop at solid world geometry.
function Hits.obstruction(attacker: Model, frame: CFrame, travel: Vector3, shape: Vector3?): number
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { attacker }
	while true do
		local result = if shape then workspace:Blockcast(frame, shape, travel, params)
			else workspace:Raycast(frame.Position, travel, params)
		if not result then return travel.Magnitude end
		local target = result.Instance:FindFirstAncestorOfClass("Model")
		if not target or not target:FindFirstChildOfClass("Humanoid") then
			return result.Distance
		end
		params:AddToFilter(target)
	end
end

export type Victims = { [Humanoid]: boolean }

function Hits.damage(parts: { BasePart | Model }, attacker: Model, origin: Vector3, amount: number, hit: Victims)
	for _, part in parts do
		if not part:IsA("BasePart") then continue end
		local model = part.Parent
		if not model or not model:IsA("Model") or model == attacker then continue end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or hit[humanoid] then continue end
		local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or part
		if not root:IsA("BasePart") then continue end
		local travel = root.Position - origin
		if Hits.obstruction(attacker, CFrame.new(origin), travel, nil) < travel.Magnitude then continue end
		hit[humanoid] = true
		humanoid:TakeDamage(amount)
	end
end

function Hits.pulse(attacker: Model, origin: Vector3, frame: CFrame, size: number | Vector3, amount: number)
	local hitbox = Hitbox.new({
		SizeOrPart = size,
		SpatialOption = if typeof(size) == "number" then "InRadius" else "InBox",
		InitialCframe = frame,
		LookingFor = "Object",
		Blacklist = { attacker },
	})
	local parts = hitbox:GetParts()
	hitbox:Destroy()
	Hits.damage(parts, attacker, origin, amount, {})
end

return Hits
