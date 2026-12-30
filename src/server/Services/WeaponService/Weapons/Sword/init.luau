--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cutout = require(ReplicatedStorage.Shared.Drawing.Cutout)
local Moveset = require(ReplicatedStorage.Shared.Sword)
local Strike = require(script.Skills.Strike)
local Spin = require(script.Skills.SwordSpin)
local Slash = require(script.Skills.FocusedSlash)
local remote = ReplicatedStorage.SwordAction

local Sword = {}
Sword.__index = Sword

export type Sword = typeof(setmetatable({} :: {
	Character: Model,
	_tool: Tool?,
	_ready: { [string]: number },
	_nextAttack: number,
	_nextEquip: number,
	_nextSubmit: number,
	_building: boolean,
	_destroyed: boolean,
	_stopSpin: (() -> ())?,
}, Sword))

function Sword.new(character: Model): Sword
	return setmetatable({
		Character = character,
		_tool = nil,
		_ready = {} :: { [string]: number },
		_nextAttack = 0,
		_nextEquip = 0,
		_nextSubmit = 0,
		_building = false,
		_destroyed = false,
		_stopSpin = nil,
	}, Sword)
end

function Sword.Submit(self: Sword, drawing: Cutout.Drawing, humanoid: Humanoid): (boolean, string?)
	local now = workspace:GetServerTimeNow()
	if self._building or now < self._nextSubmit then
		return false, "Wait a moment before sharing another sword."
	end
	self._building = true
	self._nextSubmit = now + 2
	local tool, message = Cutout.bake(drawing)
	self._building = false
	if not tool then return false, message end
	-- Baking yields. Never install a late result on a dead or replaced character.
	if self._destroyed or humanoid.Parent ~= self.Character or humanoid.Health <= 0 then
		tool:Destroy()
		return false, "Try again after respawning."
	end

	self:Stow()
	if self._tool then self._tool:Destroy() end
	tool.Name = "Sword"
	tool:SetAttribute("DrawingWeapon", true)
	tool.ToolTip = "Sword • Free"
	tool.Unequipped:Connect(function()
		if self._tool == tool and self._stopSpin then
			self._stopSpin()
		end
	end)
	self._tool = tool
	return true, nil
end

function Sword.Equip(self: Sword, player: Player, humanoid: Humanoid, backpack: Backpack)
	local tool = self._tool
	if not tool or tool.Parent == self.Character then return end
	local now = workspace:GetServerTimeNow()
	if now < self._nextEquip then
		remote:FireClient(player, "EquipRetry", self.Character, self._nextEquip)
		return
	end
	self._nextEquip = now + Moveset.Recovery

	tool.Parent = backpack
	humanoid:EquipTool(tool)
end

function Sword.Attack(self: Sword, action: string, humanoid: Humanoid, root: BasePart)
	local move = Moveset.Moves[action]
	local tool = self._tool
	if not move or not tool or tool.Parent ~= self.Character then return end
	local now = workspace:GetServerTimeNow()
	if self._stopSpin or now < self._nextAttack or now < (self._ready[action] or 0) then return end
	self._ready[action] = now + move.Cooldown
	self._nextAttack = now + Moveset.Recovery

	local origin = root.CFrame
	local range = 0
	if action == "Spin" then
		self._stopSpin = Spin.start(self.Character, tool, humanoid, root, function()
			self._stopSpin = nil
			remote:FireAllClients("SpinEnd", self.Character)
		end)
	elseif action == "Slash" then
		range = Slash.cast(self.Character, origin)
	elseif action == "M1" then
		Strike.cast(self.Character, tool, humanoid, root, now)
	end
	remote:FireAllClients(action, self.Character, now, origin, range)
end

-- Keep one server snapshot for Hold without rebuilding or uploading it again.
function Sword.Stow(self: Sword)
	if self._stopSpin then
		self._stopSpin()
	end
	if self._tool then
		self._tool.Parent = nil
	end
end

function Sword.Destroy(self: Sword)
	self._destroyed = true
	self:Stow()
	if self._tool then
		self._tool:Destroy()
		self._tool = nil
	end
	table.clear(self._ready)
end

return Sword
