--!strict

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local templates = ReplicatedStorage.VFX
local SwordVFX = {}

-- SwordSlash is a one-shot flipbook. Only emit on the clone.
function SwordVFX.swing(frame: CFrame)
	local slash = templates.SwordSlash:Clone()
	slash.CanTouch = false
	slash.CanQuery = false
	slash.CFrame = frame
	local cuts = slash.Attachment.CUTS
	cuts.Enabled = false
	slash.Parent = workspace
	cuts:Emit(1)
	Debris:AddItem(slash, cuts.Lifetime.Max)
end

-- The attachment follows the moving character without welding an anchored
-- template to it. Expiry also handles a missing SpinEnd when streaming.
function SwordVFX.spin(root: BasePart, duration: number): Attachment
	local spin = templates.SwordSpinSlash.Attachment:Clone()
	spin.Name = "SwordSpinSlash"
	spin.CUTS.LockedToPart = true
	spin.CUTS.Enabled = true
	spin.Parent = root
	spin.CUTS:Emit(1)
	Debris:AddItem(spin, duration)
	return spin
end

function SwordVFX.focusedSlash(origin: CFrame, length: number, elapsed: number, speed: number)
	local remaining = length / speed - elapsed
	if remaining <= 0 then return end

	-- The Studio mesh's pivot is on the leading edge of the crescent.
	local blade = templates.FocusedSlash:Clone()
	blade.Color = Color3.new(1, 1, 1)
	local offset = CFrame.Angles(0, 0, 0.16) * blade.PivotOffset:Inverse()
	blade.CFrame = origin * CFrame.new(0, 0, -elapsed * speed) * offset
	blade.Parent = workspace
	local motion = TweenService:Create(blade, TweenInfo.new(remaining, Enum.EasingStyle.Linear), {
		CFrame = origin * CFrame.new(0, 0, -length) * offset,
	})
	motion.Completed:Once(function()
		blade:Destroy()
	end)
	motion:Play()
end

return SwordVFX
