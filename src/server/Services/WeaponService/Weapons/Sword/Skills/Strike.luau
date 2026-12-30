--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local move = require(ReplicatedStorage.Shared.Sword).M1
local Hits = require(script.Parent.Parent.Hits)

local Strike = {}

function Strike.cast(character: Model, tool: Tool, humanoid: Humanoid, root: BasePart, started: number)
	local offset = CFrame.new(0, 0, -move.Box.Z / 2)
	local volume = Hits.box(root, offset, move.Box)
	local hitbox = Hits.new({
		SizeOrPart = move.Box,
		SpatialOption = "InBox",
		LookingFor = "Object",
		Blacklist = { character },
	})
	-- Sample immediately and throughout the swing, once per victim across all frames.
	local seen: Hits.Victims = {}
	local function sample()
		local origin = root.CFrame
		hitbox:SetCFrame(origin * offset)
		Hits.damage(hitbox:GetParts(), character, origin.Position, move.Damage, seen)
	end
	sample()
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if workspace:GetServerTimeNow() >= started + move.Duration
			or tool.Parent ~= character or root.Parent ~= character or humanoid.Health <= 0
			or humanoid:GetAttribute("StunUntil") or not character:IsDescendantOf(workspace) then
			connection:Disconnect()
			volume:Destroy()
			hitbox:Destroy()
			return
		end
		sample()
	end)
end

return Strike
