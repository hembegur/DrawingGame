--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local clips = ReplicatedStorage.Animations.Sword

local Animations = {}
Animations.__index = Animations

export type Animations = typeof(setmetatable({} :: {
	_tracks: { [string]: AnimationTrack },
	_action: AnimationTrack?,
}, Animations))

-- Only the owning client plays tracks on the character's replicated Animator.
-- Reuse them across equips and casts for the lifetime of the character.
function Animations.new(animator: Animator): Animations
	local tracks: { [string]: AnimationTrack } = {}
	for _, clip in clips:GetChildren() do
		if not clip:IsA("Animation") then continue end
		local track = animator:LoadAnimation(clip)
		track.Priority = if clip.Name == "IdleAnim" then Enum.AnimationPriority.Idle else Enum.AnimationPriority.Action
		tracks[clip.Name] = track
	end
	return setmetatable({ _tracks = tracks, _action = nil }, Animations)
end

function Animations.StopAction(self: Animations)
	if self._action then
		self._action:Stop(0.08)
		self._action = nil
	end
end

function Animations.StopSpin(self: Animations)
	-- A delayed cancellation must not stop the next equip or strike.
	if self._action and self._action.Looped then
		self:StopAction()
	end
end

function Animations.Play(self: Animations, name: string, duration: number?, looped: boolean?)
	self:StopAction()
	local track = self._tracks[name]
	if not track then return end
	local speed = if duration and track.Length > 0 then track.Length / duration else 1
	track.Looped = looped == true
	track:Play(0.06, 1, speed)
	self._action = track
end

function Animations.Equip(self: Animations)
	local idle = self._tracks.IdleAnim
	if idle then
		idle.Looped = true
		idle:Play()
	end
	self:Play("EquipAnim")
end

function Animations.Stow(self: Animations)
	local idle = self._tracks.IdleAnim
	if idle then
		idle:Stop()
	end
	self:Play("UnequipAnim")
end

function Animations.Destroy(self: Animations)
	for _, track in self._tracks do
		track:Stop()
		track:Destroy()
	end
	self._action = nil
	table.clear(self._tracks)
end

return Animations
