--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sword = require(ReplicatedStorage.Shared.Sword)
local Hits = require(script.Parent.Services.SwordHits)
local remote = ReplicatedStorage.SwordAction

type State = {
	tool: Tool?,
	character: Model,
	ready: { [string]: number },
	nextAttack: number,
	nextEquip: number,
	stopSpin: (() -> ())?,
}

local states: { [Player]: State } = {}

local function stow(state: State)
	if state.stopSpin then state.stopSpin() end
	if state.tool then
		state.tool:Destroy()
		state.tool = nil
	end
end

-- Only the local owner adds the drawn mesh. The server owns the actual Tool
-- and checks that this exact instance is equipped before accepting an attack.
local function equip(state: State, humanoid: Humanoid, backpack: Backpack)
	local tool = state.tool
	if not tool then
		tool = Instance.new("Tool")
		tool.Name = "Sword"
		tool.CanBeDropped = false
		tool.ToolTip = "Sword • Free"
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Size = Vector3.one * 0.25
		handle.Transparency = 1
		handle.Massless = true
		handle.CanCollide = false
		handle.CanTouch = false
		handle.CanQuery = false
		handle.Parent = tool
		tool.Unequipped:Connect(function()
			if state.tool == tool and state.stopSpin then state.stopSpin() end
		end)
		state.tool = tool
	end
	if tool and tool.Parent ~= state.character then
		tool.Parent = backpack
		humanoid:EquipTool(tool)
	end
end

local function spin(state: State, humanoid: Humanoid, root: BasePart)
	local move = Sword.Spin
	local speed, rotate = humanoid.WalkSpeed, humanoid.AutoRotate
	local boost = speed * move.SpeedMultiplier
	humanoid.WalkSpeed = boost
	humanoid.AutoRotate = false
	local attachment = Instance.new("Attachment")
	attachment.Name = "SpinAxis"
	attachment.Parent = root
	local motor = Instance.new("AngularVelocity")
	motor.Attachment0 = attachment
	motor.RelativeTo = Enum.ActuatorRelativeTo.World
	motor.AngularVelocity = Vector3.yAxis * (2 * math.pi * move.Pulses / move.Duration)
	motor.MaxTorque = 1000000
	motor.Parent = attachment

	local death: RBXScriptConnection
	local function stop()
		if state.stopSpin ~= stop then return end
		state.stopSpin = nil
		death:Disconnect()
		attachment:Destroy()
		if root.Parent then
			root.AssemblyAngularVelocity *= Vector3.new(1, 0, 1)
		end
		if humanoid.WalkSpeed == boost then humanoid.WalkSpeed = speed end
		humanoid.AutoRotate = rotate
		remote:FireAllClients("SpinEnd", state.character)
	end
	state.stopSpin = stop
	death = humanoid.Died:Connect(stop)
	task.delay(move.Duration, stop)
	for index = 0, move.Pulses - 1 do
		task.delay(index * move.Duration / move.Pulses, function()
			if state.stopSpin ~= stop then return end
			if not state.tool or state.tool.Parent ~= state.character or humanoid.Health <= 0 or not root.Parent then
				stop()
				return
			end
			Hits.pulse(state.character, root.CFrame, true)
		end)
	end
end

local function clear(player: Player)
	local state = states[player]
	if state then
		stow(state)
		states[player] = nil
	end
end

local function watch(player: Player)
	player.CharacterRemoving:Connect(function(character)
		if states[player] and states[player].character == character then clear(player) end
	end)
end

Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(clear)
for _, player in Players:GetPlayers() do watch(player) end

remote.OnServerEvent:Connect(function(player: Player, action: unknown)
	if typeof(action) ~= "string" then return end
	local character = player.Character
	if not character then return end
	local now = workspace:GetServerTimeNow()
	local state = states[player]
	if action == "Stow" then
		if state then stow(state) end
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then return end
	if action == "Equip" then
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then return end
		if not state or state.character ~= character then
			clear(player)
			state = { character = character, ready = {}, nextAttack = 0, nextEquip = 0, tool = nil, stopSpin = nil } :: State
			states[player] = state
		end
		if now < state.nextEquip then
			remote:FireClient(player, "EquipRetry", character, state.nextEquip)
			return
		end
		state.nextEquip = now + 0.2
		equip(state, humanoid, backpack)
		return
	end

	local move = Sword.Moves[action]
	if not move then return end
	if not state or state.character ~= character or not state.tool or state.tool.Parent ~= character then return end
	if state.stopSpin or now < state.nextAttack or now < (state.ready[action] or 0) then return end
	state.ready[action] = now + move.Cooldown
	state.nextAttack = now + Sword.Recovery

	local origin = root.CFrame
	local range = 0
	if action == "Spin" then
		spin(state, humanoid, root)
	elseif action == "Slash" then
		range = Hits.slash(character, origin)
	else
		Hits.pulse(character, origin, false)
	end
	remote:FireAllClients(action, character, now, origin, range)
end)
