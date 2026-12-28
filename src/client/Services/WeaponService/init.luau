--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Sword = require(script.Weapons.Sword)
local moveset = require(ReplicatedStorage.Shared.Sword)
local Cutout = require(script.Parent.DrawService.Cutout)

local player = Players.LocalPlayer
local remote = ReplicatedStorage.SwordAction
local WeaponService = {}
WeaponService.__index = WeaponService

type Action = "M1" | "Spin" | "Slash"
local actions: { Action } = { "M1", "Spin", "Slash" }
local keys = { M1 = "M1", Spin = "Q", Slash = "E" }

local function buildHud()
	local screen = Instance.new("ScreenGui")
	screen.Name = "SwordControls"
	screen.ResetOnSpawn = false
	screen.Enabled = false
	local buttons: { [string]: TextButton } = {}
	for i, action in actions do
		local button = Instance.new("TextButton")
		button.Name = action
		button.Size = UDim2.fromOffset(150, 41)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -14, 0.5, (i - 2) * 47)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 14
		button.TextColor3 = Color3.new(1, 1, 1)
		button.BackgroundColor3 = Color3.fromHex("302C56")
		button.Parent = screen
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = button
		buttons[action] = button
	end
	return screen, buttons
end

export type WeaponService = typeof(setmetatable({} :: {
	_screen: ScreenGui,
	_buttons: { [string]: TextButton },
	_context: InputContext,
	_item: Cutout.Item?,
	_active: Tool?,
	_visual: MeshPart?,
	_sword: Sword.Sword,
	_connections: { RBXScriptConnection },
	_equipConnections: { RBXScriptConnection },
}, WeaponService))

function WeaponService.new(): WeaponService
	local screen, buttons = buildHud()
	local context = Instance.new("InputContext")
	context.Name = "SwordInputs"
	context.Enabled = false
	return setmetatable({
		_screen = screen,
		_buttons = buttons,
		_context = context,
		_item = nil,
		_active = nil,
		_visual = nil,
		_sword = Sword.new(),
		_connections = {} :: { RBXScriptConnection },
		_equipConnections = {} :: { RBXScriptConnection },
	}, WeaponService)
end

function WeaponService._attack(self: WeaponService, action: Action)
	local now = workspace:GetServerTimeNow()
	if not self._active or self._active.Parent ~= player.Character or UserInputService:GetFocusedTextBox() then return end
	if self._sword:Remaining(action, now) > 0 then return end
	remote:FireServer(action)
end

function WeaponService._refresh(self: WeaponService)
	local now = workspace:GetServerTimeNow()
	for _, action in actions do
		local remaining = self._sword:Remaining(action, now)
		local button = self._buttons[action]
		local label = if remaining > 0 then string.format("%.1f", remaining) else keys[action]
		button.Text = `{label}   {moveset.Moves[action].Name}`
		button.BackgroundColor3 = if remaining > 0 then Color3.fromHex("625F75")
			elseif action == "M1" then Color3.fromHex("302C56") else Color3.fromHex("6551D9")
	end
end

function WeaponService._deactivate(self: WeaponService)
	self._active = nil
	self._sword:Stow()
	self._screen.Enabled = false
	self._context.Enabled = false
	if self._visual then
		self._visual:Destroy()
		self._visual = nil
	end
end

function WeaponService.Equip(self: WeaponService, item: Cutout.Item)
	local character = player.Character
	if not character then return end
	if self._item then
		self:Stow()
	end
	-- Replace the client preview with the server's Sword. Keep its image and
	-- mesh alive in the saved snapshot so the player can reopen the editor.
	item.Tool.Parent = nil
	self._item = item
	local function attach()
		if self._active or self._item ~= item then return end
		local tool = character:FindFirstChild("Sword")
		if not tool or not tool:IsA("Tool") or not tool:GetAttribute("DrawingWeapon") then return end
		local handle = tool:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") then return end
		self._active = tool
		local visual = item.Handle:Clone()
		visual.Name = "Artwork"
		visual.CFrame = handle.CFrame * item.Tool.Grip:Inverse()
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = visual
		weld.C1 = item.Tool.Grip
		weld.Parent = visual
		self._visual = visual
		visual.Parent = tool
		self._sword:Equip(character)
		self:_refresh()
		self._screen.Enabled = true
		self._context.Enabled = true
	end
	table.insert(self._equipConnections, character.DescendantAdded:Connect(function(child)
		if child.Name == "Sword" or child.Name == "Handle" then
			attach()
		end
	end))
	table.insert(self._equipConnections, character.ChildRemoved:Connect(function(child)
		if child == self._active then
			self:_deactivate()
		end
	end))
	remote:FireServer("Equip")
	attach()
end

function WeaponService.Stow(self: WeaponService)
	for _, connection in self._equipConnections do
		connection:Disconnect()
	end
	table.clear(self._equipConnections)
	self:_deactivate()
	if self._item then
		remote:FireServer("Stow")
	end
	self._item = nil
end

function WeaponService.Start(self: WeaponService)
	local function bind(action: Action, codes: { Enum.KeyCode })
		local input = Instance.new("InputAction")
		input.Name = action
		input.Type = Enum.InputActionType.Bool
		for _, code in codes do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = code
			binding.Parent = input
		end
		input.Pressed:Connect(function()
			self:_attack(action)
		end)
		input.Parent = self._context
	end
	bind("M1", { Enum.KeyCode.ButtonR2 })
	bind("Spin", { Enum.KeyCode.Q, Enum.KeyCode.ButtonX })
	bind("Slash", { Enum.KeyCode.E, Enum.KeyCode.ButtonY })
	for _, action in actions do
		self._buttons[action].Activated:Connect(function()
			self:_attack(action)
		end)
	end
	self._context.Parent = ReplicatedStorage
	self._screen.Parent = player:WaitForChild("PlayerGui")
	local function connect(connection: RBXScriptConnection)
		table.insert(self._connections, connection)
	end
	connect(UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:_attack("M1")
		end
	end))
	connect(remote.OnClientEvent:Connect(function(action, character, started, origin, length)
		if not character then return end
		if action == "EquipRetry" then
			task.delay(math.max(0, started - workspace:GetServerTimeNow()) + 0.05, function()
				if self._item and not self._active and player.Character == character then
					remote:FireServer("Equip")
				end
			end)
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
	end))
end

function WeaponService.Destroy(self: WeaponService)
	self:Stow()
	for _, connection in self._connections do
		connection:Disconnect()
	end
	self._sword:Destroy()
	self._screen:Destroy()
	self._context:Destroy()
end

return WeaponService
