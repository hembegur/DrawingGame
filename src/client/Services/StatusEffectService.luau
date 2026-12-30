--!strict

local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local StatusEffectService = {}
local connections: { RBXScriptConnection } = {}

local indicators: { [BasePart]: Frame } = {}

-- Only track stunned heads. Project into the HUD so the labels stay legible at a distance.
local function bindIndicators(hud: ScreenGui)
	local function add(head: Instance)
		if not head:IsA("BasePart") or indicators[head] then return end
		local marker = hud.StunIndicator:Clone()
		marker.Name = "Stunned"
		marker.Parent = hud
		indicators[head] = marker
	end
	local function remove(head: Instance)
		if not head:IsA("BasePart") then return end
		local marker = indicators[head]
		if marker then
			marker:Destroy()
			indicators[head] = nil
		end
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal("StunnedHead"):Connect(add))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal("StunnedHead"):Connect(remove))
	for _, head in CollectionService:GetTagged("StunnedHead") do add(head) end

	local sketchbook = player.PlayerGui:WaitForChild("Sketchbook")
	table.insert(connections, RunService.PreRender:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then return end
		for head, marker in indicators do
			local point, onScreen = camera:WorldToScreenPoint(head.Position + Vector3.yAxis * 2.4)
			marker.Visible = onScreen and point.Z <= 100 and head.Parent ~= player.Character
				and sketchbook.Reopen.Visible
			if marker.Visible then
				marker.Position = UDim2.fromOffset(point.X, point.Y)
			end
		end
	end))
end

function StatusEffectService:Start()
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("WeaponHUD") :: ScreenGui
	bindIndicators(hud)
	local right = hud.Right
	local effects = right.Effects
	local function resize()
		local w, h = hud.AbsoluteSize.X, hud.AbsoluteSize.Y
		-- Leave the lower corner free for Roblox's jump button on touch screens.
		local reserve = if UserInputService.TouchEnabled then (if h > 460 then 150 else 102) else 0
		local available = math.max(0, h - reserve)
		local scale = math.clamp(math.min(h / 415, w / 495, available / 256), 0.55, 1)
		right.Fit.Scale = scale
		local y = math.min(h / 2, available - 125 * scale)
		right.Position = UDim2.new(1, -12, 0, math.max(125 * scale, y))
	end
	resize()
	table.insert(connections, hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize))
	local nextUpdate = 0
	table.insert(connections, RunService.Heartbeat:Connect(function()
		if os.clock() < nextUpdate then return end
		nextUpdate = os.clock() + 0.05
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local now = workspace:GetServerTimeNow()
		for _, name in { "SpeedBoost", "Stun" } do
			local untilTime = humanoid and humanoid:GetAttribute(name .. "Until")
			local row = effects[name]
			row.Visible = untilTime ~= nil and untilTime > now
			if row.Visible then row.Value.Text = string.format("%.1fs", untilTime - now) end
		end
		local stacks = humanoid and humanoid:GetAttribute("BurnStacks")
		effects.Burn.Visible = stacks ~= nil
		if stacks then effects.Burn.Value.Text = "×" .. stacks end
	end))
end

function StatusEffectService:Destroy()
	for _, connection in connections do connection:Disconnect() end
	table.clear(connections)
	for _, marker in indicators do marker:Destroy() end
	table.clear(indicators)
end

return StatusEffectService
