--!strict

local RunService = game:GetService("RunService")
local Sword = require(game:GetService("ReplicatedStorage").Shared.Sword)

local SwordEffects = {}
local spinning: { [Model]: Model } = {}

-- Local, non-queryable streaks only. Damage and travel distance come from
-- the server. No character animation tracks are loaded for these attacks.
local function arc(width: number, depth: number, color: Color3): Model
	local effect = Instance.new("Model")
	effect.Name = "SwordArc"
	local previous = Vector3.new(-width / 2, 0, depth)
	for i = 1, 16 do
		local x = i / 8 - 1
		local point = Vector3.new(x * width / 2, 0, depth * x * x)
		local thickness = 0.07 + 0.25 * (1 - x * x)
		local segment = Instance.new("Part")
		segment.Anchored = true
		segment.CanCollide = false
		segment.CanTouch = false
		segment.CanQuery = false
		segment.CastShadow = false
		segment.Material = Enum.Material.Neon
		segment.Color = color
		segment.Size = Vector3.new(thickness, thickness * 0.55, (point - previous).Magnitude + 0.06)
		segment.CFrame = CFrame.lookAt((point + previous) / 2, point)
		segment.Parent = effect
		previous = point
	end
	effect.WorldPivot = CFrame.identity
	return effect
end

function SwordEffects.play(action: string, character: Model, started: number, origin: CFrame, length: number)
	if action == "SpinEnd" then
		spinning[character] = nil
		return
	end
	local effect: Model
	local duration: number
	if action == "Slash" then
		duration = length / Sword.Slash.Speed
		effect = arc(Sword.Slash.Width, 1.4, Color3.fromHex("53E5FF"))
	elseif action == "Spin" then
		duration = Sword.Spin.Duration
		effect = arc(Sword.Spin.Radius * 1.8, Sword.Spin.Radius * 0.56, Color3.fromHex("AD87FF"))
		spinning[character] = effect
	else
		duration = 0.18
		effect = arc(Sword.M1.Box.X, 1.5, Color3.fromHex("FFDD85"))
	end

	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = math.max(0, workspace:GetServerTimeNow() - started)
		local root = character:FindFirstChild("HumanoidRootPart")
		if elapsed >= duration or (action == "Spin" and (spinning[character] ~= effect or not root)) then
			connection:Disconnect()
			if spinning[character] == effect then spinning[character] = nil end
			effect:Destroy()
			return
		end
		local progress = elapsed / duration
		if action == "Slash" then
			effect:PivotTo(origin * CFrame.new(0, 0, -length * progress) * CFrame.Angles(0, 0, 0.16))
		elseif action == "Spin" and root and root:IsA("BasePart") then
			effect:PivotTo(CFrame.new(root.Position) * CFrame.Angles(0, progress * math.pi * 2 * Sword.Spin.Pulses, 0)
				* CFrame.new(0, 0, -Sword.Spin.Radius))
		else
			effect:PivotTo(origin * CFrame.new(0, 0.6 - progress, -2 - progress * 3) * CFrame.Angles(0, 0, -0.4))
		end
		effect.Parent = workspace
	end)
end

return SwordEffects
