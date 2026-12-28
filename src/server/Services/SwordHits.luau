--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Sword = require(ReplicatedStorage.Shared.Sword)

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

local SwordHits = {}

-- Pierce characters and accessories, but stop at solid world geometry.
local function obstruction(attacker: Model, frame: CFrame, travel: Vector3, shape: Vector3?): number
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

type Victims = { [Humanoid]: boolean }

local function damage(parts: { BasePart | Model }, attacker: Model, origin: Vector3, amount: number, hit: Victims)
	for _, part in parts do
		if not part:IsA("BasePart") then continue end
		local model = part.Parent
		if not model or not model:IsA("Model") or model == attacker then continue end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or hit[humanoid] then continue end
		local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or part
		if not root:IsA("BasePart") then continue end
		local travel = root.Position - origin
		if obstruction(attacker, CFrame.new(origin), travel, nil) < travel.Magnitude then continue end
		hit[humanoid] = true
		humanoid:TakeDamage(amount)
	end
end

function SwordHits.pulse(attacker: Model, frame: CFrame, spin: boolean)
	local size = Sword.M1.Box
	local hitbox = Hitbox.new({
		SizeOrPart = if spin then Sword.Spin.Radius else size,
		SpatialOption = if spin then "InRadius" else "InBox",
		InitialCframe = if spin then frame else frame * CFrame.new(0, 0, -size.Z / 2),
		LookingFor = "Object",
		Blacklist = { attacker },
	})
	local parts = hitbox:GetParts()
	hitbox:Destroy()
	damage(parts, attacker, frame.Position, if spin then Sword.Spin.Damage else Sword.M1.Damage, {})
end

function SwordHits.slash(attacker: Model, origin: CFrame): number
	local move = Sword.Slash
	local length = obstruction(attacker, origin, origin.LookVector * move.Range, Vector3.new(move.Width, move.Height, 0.1))
	if length <= 0 then return 0 end

	-- Sweep the entire distance traveled since the previous frame. The same
	-- Humanoid may overlap many segments and limbs but takes one hit per cast.
	local hitbox = Hitbox.new({
		SizeOrPart = Vector3.new(move.Width, move.Height, 1),
		SpatialOption = "InBox",
		LookingFor = "Object",
		Blacklist = { attacker },
	})
	local seen: Victims = {}
	local previous = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		local distance = math.min(length, previous + move.Speed * dt)
		if distance > previous then
			hitbox.Size = Vector3.new(move.Width, move.Height, distance - previous)
			hitbox:SetCFrame(origin * CFrame.new(0, 0, -(previous + distance) / 2))
			damage(hitbox:GetParts(), attacker, origin.Position, move.Damage, seen)
			previous = distance
		end
		if previous >= length then
			connection:Disconnect()
			hitbox:Destroy()
		end
	end)
	return length
end

return SwordHits
