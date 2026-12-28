--!strict

-- Give the standalone Rojo build somewhere to spawn when there is no map.
if game:GetService("RunService"):IsStudio()
	and not workspace:FindFirstChildOfClass("SpawnLocation")
	and not workspace:FindFirstChild("Baseplate") then
	local platform = Instance.new("Part")
	platform.Name = "PracticeFloor"
	platform.Anchored = true
	platform.Size = Vector3.new(100, 1, 140)
	platform.Position = Vector3.new(0, -0.5, -30)
	platform.Color = Color3.fromHex("B6BFD7")
	platform.Parent = workspace
	local pad = Instance.new("SpawnLocation")
	pad.Anchored = true
	pad.Size = Vector3.new(8, 1, 8)
	pad.Position = Vector3.new(0, 0.5, 0)
	pad.Parent = workspace
end
