--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cutout = require(ReplicatedStorage.Shared.Drawing.Cutout)
local Sword = require(ReplicatedStorage.Shared.Sword)
local Crossbow = require(ReplicatedStorage.Shared.Crossbow)
local models = ReplicatedStorage.Models.Crossbow
local weapons = script.Parent.Weapons
local Arrow = require(weapons.Crossbow.Arrow)
local Trap = require(weapons.Crossbow.BearTrap)
local Retreat = require(weapons.Crossbow.TacticalRetreat)
local Strike = require(weapons.Sword.Skills.Strike)
local Spin = require(weapons.Sword.Skills.SwordSpin)
local Slash = require(weapons.Sword.Skills.FocusedSlash)
local remote = ReplicatedStorage.SwordAction

local Loadout = {}
Loadout.__index = Loadout

export type Loadout = typeof(setmetatable({} :: {
	Character: Model,
	_tools: { [string]: Tool },
	_tool: Tool?,
	_arrow: Content,
	_trap: Content,
	_removeTrap: (() -> ())?,
	_stun: RBXScriptConnection?,
	_ready: { [string]: number },
	_nextAttack: number,
	_nextEquip: number,
	_nextSubmit: number,
	_building: boolean,
	_destroyed: boolean,
	_cancel: (() -> ())?,
}, Loadout))

function Loadout.new(character: Model): Loadout
	return setmetatable({
		Character = character,
		_tools = {} :: { [string]: Tool },
		_tool = nil,
		_arrow = models.DefaultArrow.ColorMapContent,
		_trap = models.DefaultTrap.ColorMapContent,
		_ready = {} :: { [string]: number },
		_nextAttack = 0,
		_nextEquip = 0,
		_nextSubmit = 0,
		_building = false,
		_destroyed = false,
		_cancel = nil,
	}, Loadout)
end

function Loadout.Submit(self: Loadout, name: string, drawing: Cutout.Drawing, humanoid: Humanoid, arrow: Cutout.Artwork?, trap: Cutout.Artwork?): (boolean, string?)
	local now = workspace:GetServerTimeNow()
	if self._building or now < self._nextSubmit then
		return false, "Wait a moment before sharing another weapon."
	end
	self._building = true
	self._nextSubmit = now + 2
	local tool, message = Cutout.bake(drawing)
	local arrowArt: Content? = models.DefaultArrow.ColorMapContent
	local trapArt: Content? = models.DefaultTrap.ColorMapContent
	if tool and name == "Crossbow" then
		if arrow then arrowArt = Cutout.bakeImage(arrow) end
		if trap then trapArt = Cutout.bakeImage(trap) end
	end
	self._building = false
	if not tool then return false, message end
	if not arrowArt or not trapArt then
		tool:Destroy()
		return false, "Couldn't share the arrow or trap. Try again."
	end
	-- Baking yields. Never install a late result on a dead or replaced character.
	if self._destroyed or humanoid.Parent ~= self.Character or humanoid.Health <= 0 then
		tool:Destroy()
		return false, "Try again after respawning."
	end

	self:Stow()
	local old = self._tools[name]
	if old then old:Destroy() end
	if name == "Crossbow" then
		self._arrow, self._trap = arrowArt, trapArt
	end
	if not self._stun then
		self._stun = humanoid:GetAttributeChangedSignal("StunUntil"):Connect(function()
			if humanoid:GetAttribute("StunUntil") and self._cancel then self._cancel() end
		end)
	end
	tool.Name = name
	tool:SetAttribute("DrawingWeapon", true)
	tool.ToolTip = name .. " • Free"
	tool.Unequipped:Connect(function()
		if self._tool == tool and self._cancel then self._cancel() end
	end)
	self._tools[name] = tool
	return true, nil
end

function Loadout.Equip(self: Loadout, player: Player, humanoid: Humanoid, backpack: Backpack, name: string)
	local tool = self._tools[name]
	if not tool or tool.Parent == self.Character then return end
	local now = workspace:GetServerTimeNow()
	if now < self._nextEquip then
		remote:FireClient(player, "EquipRetry", self.Character, self._nextEquip)
		return
	end
	self._nextEquip = now + 0.2
	self:Stow()
	self._tool = tool

	tool.Parent = backpack
	humanoid:EquipTool(tool)
end

function Loadout.Attack(self: Loadout, action: string, humanoid: Humanoid, root: BasePart, aim: unknown)
	local tool = self._tool
	if not tool or tool.Parent ~= self.Character or humanoid:GetAttribute("StunUntil") then return end
	local moveset = if tool.Name == "Crossbow" then Crossbow else Sword
	local move = moveset.Moves[action]
	local now = workspace:GetServerTimeNow()
	if not move or self._cancel or now < self._nextAttack or now < (self._ready[action] or 0) then return end

	local origin = root.CFrame
	local range = 0
	if action == "Shoot" then
		if typeof(aim) ~= "Vector3" or not (aim.Magnitude > 0.99 and aim.Magnitude < 1.01) then return end
		Arrow.fire(self.Character, root.Position, aim.Unit, Crossbow.Shoot.Damage, self._arrow)
	elseif action == "Retreat" then
		if root.Anchored or humanoid.Sit then return end
		self._cancel = Retreat.start(self.Character, humanoid, root, self._arrow, function()
			self._cancel = nil
		end)
	elseif action == "Trap" then
		local remove = Trap.place(self.Character, root, self._trap)
		if not remove then return end
		if self._removeTrap then self._removeTrap() end
		self._removeTrap = remove
	elseif action == "Spin" then
		self._cancel = Spin.start(self.Character, tool, humanoid, root, function()
			self._cancel = nil
			remote:FireAllClients("SpinEnd", self.Character)
		end)
	elseif action == "Slash" then
		range = Slash.cast(self.Character, origin)
	elseif action == "M1" then
		Strike.cast(self.Character, tool, humanoid, root, now)
	end
	self._ready[action] = now + move.Cooldown
	self._nextAttack = now + moveset.Recovery
	remote:FireAllClients(action, self.Character, now, origin, range)
end

-- Keep each confirmed drawing available for Hold until the character respawns.
function Loadout.Stow(self: Loadout)
	if self._cancel then self._cancel() end
	if self._tool then
		self._tool.Parent = nil
		self._tool = nil
	end
end

function Loadout.Destroy(self: Loadout)
	self._destroyed = true
	self:Stow()
	if self._stun then self._stun:Disconnect() end
	if self._removeTrap then self._removeTrap() end
	for _, tool in self._tools do tool:Destroy() end
	table.clear(self._tools)
	table.clear(self._ready)
end

return Loadout
