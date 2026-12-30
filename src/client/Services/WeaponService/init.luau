--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Sword = require(script.Weapons.Sword)
local Crossbow = require(script.Weapons.Crossbow)
local swordMoves = require(ReplicatedStorage.Shared.Sword)
local bowMoves = require(ReplicatedStorage.Shared.Crossbow)

local player = Players.LocalPlayer
local remote = ReplicatedStorage.SwordAction
local WeaponService = {}
WeaponService.__index = WeaponService

local keys = { "M1", "Q", "E" }
local swordActions = { "M1", "Spin", "Slash" }
local bowActions = { "Shoot", "Retreat", "Trap" }

local function stunned(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid:GetAttribute("StunUntil") ~= nil
end

export type WeaponService = typeof(setmetatable({} :: {
	_buttons: Frame,
	_name: string,
	_bow: Crossbow.Crossbow,
	_context: InputContext,
	_holding: boolean,
	_active: Tool?,
	_sword: Sword.Sword,
	_connections: { RBXScriptConnection },
	_equipConnections: { RBXScriptConnection },
}, WeaponService))

function WeaponService.new(): WeaponService
	local buttons = player:WaitForChild("PlayerGui"):WaitForChild("WeaponHUD").Right.Actions
	local context = Instance.new("InputContext")
	context.Name = "WeaponInputs"
	context.Enabled = false
	return setmetatable({
		_name = "Sword",
		_bow = Crossbow.new(),
		_buttons = buttons,
		_context = context,
		_holding = false,
		_active = nil,
		_sword = Sword.new(),
		_connections = {} :: { RBXScriptConnection },
		_equipConnections = {} :: { RBXScriptConnection },
	}, WeaponService)
end

function WeaponService._attack(self: WeaponService, slot: number, pointer: boolean?)
	local now = workspace:GetServerTimeNow()
	local character = player.Character
	if not character or not self._active or self._active.Parent ~= character then return end
	if stunned() or UserInputService:GetFocusedTextBox() then return end
	local bow = self._name == "Crossbow"
	local action = if bow then bowActions[slot] else swordActions[slot]
	local remaining = if bow then self._bow:Remaining(action, now) else self._sword:Remaining(action, now)
	if remaining > 0 then return end
	remote:FireServer(action, if action == "Shoot" then Crossbow.aim(character, pointer == true) else nil)
end

function WeaponService._refresh(self: WeaponService)
	local now = workspace:GetServerTimeNow()
	local bow = self._name == "Crossbow"
	local actions = if bow then bowActions else swordActions
	local moveset = if bow then bowMoves else swordMoves
	local blocked = stunned()
	for i, action in actions do
		local remaining = if bow then self._bow:Remaining(action, now) else self._sword:Remaining(action, now)
		local button = self._buttons[keys[i]] :: TextButton
		local label = if remaining > 0 then string.format("%.1f", remaining) else keys[i]
		button.Text = label .. "   " .. moveset.Moves[action].Name
		button.BackgroundColor3 = if blocked or remaining > 0 then Color3.fromHex("625F75")
			elseif i == 1 then Color3.fromHex("302C56") else Color3.fromHex("6551D9")
	end
end

function WeaponService._deactivate(self: WeaponService)
	self._active = nil
	self._sword:Stow()
	self._bow:Stow()
	self._buttons.Visible = false
	self._context.Enabled = false
end

function WeaponService.Equip(self: WeaponService, name: string)
	local character = player.Character
	if not character or self._holding then return end
	self._holding = true
	self._name = name
	local function attach()
		if self._active or not self._holding then return end
		local tool = character:FindFirstChild(name)
		if not tool or not tool:IsA("Tool") or not tool:GetAttribute("DrawingWeapon") then return end
		local handle = tool:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") then return end
		self._active = tool
		if name == "Crossbow" then
			self._bow:Equip(character)
		else
			self._sword:Equip(character)
		end
		self:_refresh()
		self._buttons.Visible = true
		self._context.Enabled = true
	end
	table.insert(self._equipConnections, character.DescendantAdded:Connect(function(child)
		if child.Name == name or child.Name == "Handle" then
			attach()
		end
	end))
	table.insert(self._equipConnections, character.ChildRemoved:Connect(function(child)
		if child == self._active then
			self:_deactivate()
		end
	end))
	remote:FireServer("Equip", self._name)
	attach()
end

function WeaponService.Stow(self: WeaponService)
	for _, connection in self._equipConnections do
		connection:Disconnect()
	end
	table.clear(self._equipConnections)
	self:_deactivate()
	if self._holding then
		remote:FireServer("Stow")
	end
	self._holding = false
end

function WeaponService.Start(self: WeaponService)
	local function bind(slot: number, codes: { Enum.KeyCode })
		local input = Instance.new("InputAction")
		input.Name = keys[slot]
		input.Type = Enum.InputActionType.Bool
		for _, code in codes do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = code
			binding.Parent = input
		end
		input.Pressed:Connect(function()
			self:_attack(slot)
		end)
		input.Parent = self._context
	end
	bind(1, { Enum.KeyCode.ButtonR2 })
	bind(2, { Enum.KeyCode.Q, Enum.KeyCode.ButtonX })
	bind(3, { Enum.KeyCode.E, Enum.KeyCode.ButtonY })
	for slot, key in keys do
		table.insert(self._connections, self._buttons[key].Activated:Connect(function()
			self:_attack(slot)
		end))
	end
	self._context.Parent = ReplicatedStorage
	local function connect(connection: RBXScriptConnection)
		table.insert(self._connections, connection)
	end
	connect(UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:_attack(1, true)
		end
	end))
	connect(remote.OnClientEvent:Connect(function(action, character, started, origin, length)
		if not character then return end
		if action == "EquipRetry" then
			task.delay(math.max(0, started - workspace:GetServerTimeNow()) + 0.05, function()
				if self._holding and not self._active and player.Character == character then
					remote:FireServer("Equip", self._name)
				end
			end)
		elseif bowMoves.Moves[action] or action == "Volley" then
			self._bow:Play(action, character, started)
		elseif action == "SpinEnd" then
			self._sword:EndSpin(character)
		else
			self._sword:Play(action, character, started, origin, length)
		end
	end))
	local lastUpdate = 0
	connect(RunService.Heartbeat:Connect(function()
		if self._active and os.clock() - lastUpdate >= 0.05 then
			lastUpdate = os.clock()
			self:_refresh()
		end
	end))
	connect(player.CharacterRemoving:Connect(function()
		self:Stow()
		self._sword:Reset()
		self._bow:Reset()
	end))
end

function WeaponService.Destroy(self: WeaponService)
	self:Stow()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self._sword:Destroy()
	self._bow:Reset()
	self._context:Destroy()
end

return WeaponService
