--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Animations = require(script.Parent.Animations)
local Moveset = require(ReplicatedStorage.Shared.Crossbow)
local Crossbow = {}
Crossbow.__index = Crossbow

export type Crossbow = typeof(setmetatable({} :: {
	_animations: Animations.Animations?,
	_equipped: boolean,
	_ready: { [string]: number },
	_locked: number,
}, Crossbow))

function Crossbow.new(): Crossbow
	return setmetatable({
		_animations = nil,
		_equipped = false,
		_ready = {} :: { [string]: number },
		_locked = 0,
	}, Crossbow)
end

function Crossbow.Equip(self: Crossbow, character: Model)
	self._equipped = true
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not self._animations and animator then
		self._animations = Animations.new(animator, ReplicatedStorage.Animations.Crossbow)
	end
	if self._animations then self._animations:Equip() end
end

-- Aim at the world under the pointer. HUD buttons and controllers use the camera center.
function Crossbow.aim(character: Model, pointer: boolean): Vector3?
	local camera = workspace.CurrentCamera
	local root = character:FindFirstChild("HumanoidRootPart")
	if not camera or not root or not root:IsA("BasePart") then return nil end
	local point = if pointer then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local distance = ray.Direction * Moveset.Shoot.Range
	local result = workspace:Raycast(ray.Origin, distance, params)
	local target = if result then result.Position else ray.Origin + distance
	local direction = target - root.Position
	return if direction.Magnitude > 0.01 then direction.Unit else root.CFrame.LookVector
end

function Crossbow.Remaining(self: Crossbow, action: string, now: number): number
	return math.max(self._locked, self._ready[action] or 0) - now
end

function Crossbow.Play(self: Crossbow, action: string, character: Model, started: number?)
	if character ~= Players.LocalPlayer.Character then return end
	local move = Moveset.Moves[action]
	if move and started then
		self._ready[action] = started + move.Cooldown
		self._locked = started + Moveset.Recovery
	end
	if not self._equipped then return end
	if action == "Retreat" then
		-- The owning client simulates the jump, including when already in freefall.
		-- Only an accepted cast reaches here. The server watches for the landing.
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = humanoid and humanoid.RootPart
		if not humanoid or not root or humanoid:GetAttribute("StunUntil") then return end
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		local velocity = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, Moveset.Retreat.JumpVelocity, velocity.Z)
	elseif not self._animations then
		return
	elseif action == "Trap" then
		self._animations:Play("PlaceTrapAnim")
	elseif action == "Shoot" or action == "Volley" then
		self._animations:Play("ShootAnim")
	end
end

function Crossbow.Stow(self: Crossbow)
	self._equipped = false
	if self._animations then self._animations:Stow() end
end

function Crossbow.Reset(self: Crossbow)
	self:Stow()
	if self._animations then
		self._animations:Destroy()
		self._animations = nil
	end
	table.clear(self._ready)
	self._locked = 0
end

return Crossbow
