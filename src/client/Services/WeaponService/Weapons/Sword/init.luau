--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Moveset = require(ReplicatedStorage.Shared.Sword)
local Animations = require(script.Parent.Animations)
local Strike = require(script.Skills.Strike)
local Spin = require(script.Skills.SwordSpin)
local Slash = require(script.Skills.FocusedSlash)

local Sword = {}
Sword.__index = Sword

export type Sword = typeof(setmetatable({} :: {
	_animations: Animations.Animations?,
	_equipped: boolean,
	_spins: { [Model]: Attachment },
	_ready: { [string]: number },
	_locked: number,
}, Sword))

function Sword.new(): Sword
	return setmetatable({
		_animations = nil,
		_equipped = false,
		_spins = {} :: { [Model]: Attachment },
		_ready = {} :: { [string]: number },
		_locked = 0,
	}, Sword)
end

function Sword.Equip(self: Sword, character: Model)
	self._equipped = true
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not self._animations and animator then
		self._animations = Animations.new(animator, ReplicatedStorage.Animations.Sword)
	end
	if self._animations then
		self._animations:Equip()
	end
end

function Sword.Remaining(self: Sword, action: string, now: number): number
	return math.max(self._locked, self._ready[action] or 0) - now
end

function Sword._stopSpin(self: Sword, character: Model)
	local spin = self._spins[character]
	if spin then
		self._spins[character] = nil
		spin:Destroy()
	end
end

function Sword.Stow(self: Sword)
	if not self._equipped then return end
	self._equipped = false
	local character = Players.LocalPlayer.Character
	if character then
		self:_stopSpin(character)
	end
	if self._animations then
		self._animations:Stow()
	end
end

function Sword.EndSpin(self: Sword, character: Model)
	self:_stopSpin(character)
	if character == Players.LocalPlayer.Character then
		self._locked = 0
		if self._equipped and self._animations then
			self._animations:StopSpin()
		end
	end
end

-- Every client renders accepted attacks, but only the owner updates cooldowns
-- and plays animations. The server's timestamp keeps projectiles in sync.
function Sword.Play(self: Sword, action: string, character: Model, started: number, origin: CFrame, length: number)
	local owner = character == Players.LocalPlayer.Character
	local animations = if owner and self._equipped then self._animations else nil
	local move = Moveset.Moves[action]
	if not move then return end
	if owner then
		self._ready[action] = started + move.Cooldown
		self._locked = started + (if action == "Spin" then Moveset.Spin.Duration else Moveset.Recovery)
	end
	local elapsed = math.max(0, workspace:GetServerTimeNow() - started)
	if action == "M1" then
		Strike.play(animations, character, elapsed)
	elseif action == "Slash" then
		Slash.play(animations, origin, length, elapsed)
	elseif action == "Spin" and (not owner or self._equipped) then
		self:_stopSpin(character)
		local spin = Spin.play(animations, character, elapsed)
		if spin then
			self._spins[character] = spin
			spin.Destroying:Once(function()
				if self._spins[character] == spin then
					self._spins[character] = nil
				end
			end)
		end
	end
end

function Sword.Reset(self: Sword)
	self:Stow()
	if self._animations then
		self._animations:Destroy()
		self._animations = nil
	end
	table.clear(self._ready)
	self._locked = 0
end

function Sword.Destroy(self: Sword)
	self:Reset()
	for character in self._spins do
		self:_stopSpin(character)
	end
end

return Sword
