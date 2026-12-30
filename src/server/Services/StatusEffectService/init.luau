--!strict

local RunService = game:GetService("RunService")
local SpeedBoost = require(script.SpeedBoost)
local Stun = require(script.Stun)
local Burn = require(script.Burn)

type State = { Speed: SpeedBoost.SpeedBoost?, Stun: Stun.Stun?, Burn: Burn.Burn? }
local active: { [Humanoid]: State } = {}
local heartbeat: RBXScriptConnection?
local StatusEffectService = {}

local function stateFor(humanoid: Humanoid): State
	local state = active[humanoid] or {}
	active[humanoid] = state
	return state
end

local function updateSpeed(humanoid: Humanoid, state: State, now: number)
	if state.Speed and not state.Speed:Update(humanoid, now, state.Stun ~= nil) then
		state.Speed = nil
	end
end

function StatusEffectService:SpeedBoost(humanoid: Humanoid, multiplier: number, duration: number): () -> ()
	local state = stateFor(humanoid)
	local speed = state.Speed or SpeedBoost.new(humanoid)
	state.Speed = speed
	local now = workspace:GetServerTimeNow()
	local boost = { Multiplier = multiplier, Until = now + duration }
	speed.Boosts[boost] = true
	updateSpeed(humanoid, state, now)
	return function()
		if speed.Boosts[boost] then
			speed.Boosts[boost] = nil
			updateSpeed(humanoid, state, workspace:GetServerTimeNow())
		end
	end
end

function StatusEffectService:Stun(humanoid: Humanoid, duration: number)
	if humanoid.Health <= 0 or duration <= 0 then return end
	local state = stateFor(humanoid)
	local now = workspace:GetServerTimeNow()
	state.Speed = state.Speed or SpeedBoost.new(humanoid)
	local stun = state.Stun or Stun.new(humanoid)
	state.Stun = stun
	stun.Until = math.max(stun.Until, now + duration)
	updateSpeed(humanoid, state, now)
	humanoid:SetAttribute("StunUntil", stun.Until)
end

function StatusEffectService:Burn(humanoid: Humanoid, stacks: number)
	if humanoid.Health <= 0 or stacks < 1 then return end
	local state = stateFor(humanoid)
	local burn = state.Burn or Burn.new()
	state.Burn = burn
	burn:Add(humanoid, math.floor(stacks))
end

local function clear(humanoid: Humanoid, state: State)
	active[humanoid] = nil
	if state.Stun then state.Stun:Destroy(humanoid) end
	if state.Speed then
		table.clear(state.Speed.Boosts)
		state.Speed:Update(humanoid, 0, false)
	end
	if state.Burn then humanoid:SetAttribute("BurnStacks", nil) end
end

function StatusEffectService:Start()
	heartbeat = RunService.Heartbeat:Connect(function()
		local now = workspace:GetServerTimeNow()
		for humanoid, state in active do
			if humanoid.Health <= 0 or not humanoid:IsDescendantOf(workspace) then
				clear(humanoid, state)
				continue
			end
			if state.Stun and now >= state.Stun.Until then
				state.Stun:Destroy(humanoid)
				state.Stun = nil
			end
			updateSpeed(humanoid, state, now)
			if state.Burn then
				state.Burn:Update(humanoid, now)
				if state.Burn.Stacks == 0 then state.Burn = nil end
			end
			if not state.Speed and not state.Burn then active[humanoid] = nil end
		end
	end)
end

function StatusEffectService:Destroy()
	if heartbeat then heartbeat:Disconnect() end
	for humanoid, state in active do clear(humanoid, state) end
end

return StatusEffectService
