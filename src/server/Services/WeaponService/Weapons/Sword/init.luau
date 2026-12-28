--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
	_stopSpin: (() -> ())?,
}, Sword))

function Sword.new(character: Model): Sword
	return setmetatable({
		Character = character,
		_tool = nil,
		_ready = {} :: { [string]: number },
		_nextAttack = 0,
		_nextEquip = 0,
		_stopSpin = nil,
	}, Sword)
end

function Sword.Equip(self: Sword, player: Player, humanoid: Humanoid, backpack: Backpack)
	local now = workspace:GetServerTimeNow()
	if now < self._nextEquip then
		remote:FireClient(player, "EquipRetry", self.Character, self._nextEquip)
		return
	end
	self._nextEquip = now + Moveset.Recovery

	-- The client adds the artwork. The server only trusts this exact tool.
	local tool = self._tool
	if not tool then
		tool = Instance.new("Tool")
		tool.Name = "Sword"
		tool:SetAttribute("DrawingWeapon", true)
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
			if self._tool == tool and self._stopSpin then
				self._stopSpin()
			end
		end)
		self._tool = tool
	end
	if tool and tool.Parent ~= self.Character then
		tool.Parent = backpack
		humanoid:EquipTool(tool)
	end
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
		Strike.cast(self.Character, origin)
	end
	remote:FireAllClients(action, self.Character, now, origin, range)
end

-- Stowing cancels a spin, but the character retains its cooldowns.
function Sword.Stow(self: Sword)
	if self._stopSpin then
		self._stopSpin()
	end
	if self._tool then
		self._tool:Destroy()
		self._tool = nil
	end
end

function Sword.Destroy(self: Sword)
	self:Stow()
	table.clear(self._ready)
end

return Sword
