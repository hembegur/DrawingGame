--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Sword = require(ReplicatedStorage.Shared.Sword)
local Hits = require(script.Parent.Parent.Hits)

local FocusedSlash = {}

function FocusedSlash.cast(attacker: Model, origin: CFrame): number
	local move = Sword.Slash
	local length =
		Hits.obstruction(attacker, origin, origin.LookVector * move.Range, Vector3.new(move.Width, move.Height, 0.1))
	if length <= 0 then
		return 0
	end

	-- Sweep the entire distance traveled since the previous frame. The same
	-- Humanoid may overlap many segments and limbs but takes one hit per cast.
	local hitbox = Hits.new({
		SizeOrPart = Vector3.new(move.Width, move.Height, 1),
		SpatialOption = "InBox",
		LookingFor = "Object",
		Blacklist = { attacker },
	})
	local seen: Hits.Victims = {}
	local volume = Hits.box(workspace.Terrain, origin, Vector3.new(move.Width, move.Height, 0))
	local previous = 0
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		local distance = math.min(length, previous + move.Speed * dt)
		if distance > previous then
			local size = Vector3.new(move.Width, move.Height, distance - previous)
			local frame = origin * CFrame.new(0, 0, -(previous + distance) / 2)
			hitbox.Size = size
			hitbox:SetCFrame(frame)
			volume.Size, volume.CFrame = size, frame
			Hits.damage(hitbox:GetParts(), attacker, origin.Position, move.Damage, seen)
			previous = distance
		end
		if previous >= length then
			connection:Disconnect()
			volume:Destroy()
			hitbox:Destroy()
		end
	end)
	return length
end

return FocusedSlash
