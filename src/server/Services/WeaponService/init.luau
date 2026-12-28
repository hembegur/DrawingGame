--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sword = require(script.Weapons.Sword)
local remote = ReplicatedStorage.SwordAction

local WeaponService = {}
WeaponService.__index = WeaponService

export type WeaponService = typeof(setmetatable({} :: {
	_weapons: { [Player]: Sword.Sword },
	_connections: { RBXScriptConnection },
	_removing: { [Player]: RBXScriptConnection },
}, WeaponService))

function WeaponService.new(): WeaponService
	return setmetatable({
		_weapons = {},
		_connections = {},
		_removing = {},
	}, WeaponService)
end

function WeaponService._clear(self: WeaponService, player: Player)
	local weapon = self._weapons[player]
	if weapon then
		self._weapons[player] = nil
		weapon:Destroy()
	end
end

function WeaponService._request(self: WeaponService, player: Player, action: unknown)
	if typeof(action) ~= "string" then return end
	local weapon = self._weapons[player]
	if action == "Stow" then
		if weapon then
			weapon:Stow()
		end
		return
	end

	local character = player.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then return end

	if action == "Equip" then
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then return end
		if not weapon or weapon.Character ~= character then
			self:_clear(player)
			weapon = Sword.new(character)
			self._weapons[player] = weapon
		end
		weapon:Equip(player, humanoid, backpack)
	elseif weapon and weapon.Character == character then
		weapon:Attack(action, humanoid, root)
	end
end

function WeaponService.Start(self: WeaponService)
	local function watch(player: Player)
		if self._removing[player] then return end
		self._removing[player] = player.CharacterRemoving:Connect(function(character)
			local weapon = self._weapons[player]
			if weapon and weapon.Character == character then
				self:_clear(player)
			end
		end)
	end
	table.insert(self._connections, Players.PlayerAdded:Connect(watch))
	table.insert(self._connections, Players.PlayerRemoving:Connect(function(player)
		local connection = self._removing[player]
		if connection then
			connection:Disconnect()
		end
		self._removing[player] = nil
		self:_clear(player)
	end))
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	table.insert(self._connections, remote.OnServerEvent:Connect(function(player, action)
		self:_request(player, action)
	end))
end

function WeaponService.Destroy(self: WeaponService)
	for _, connection in self._connections do
		connection:Disconnect()
	end
	for _, connection in self._removing do
		connection:Disconnect()
	end
	for player in self._weapons do
		self:_clear(player)
	end
	table.clear(self._removing)
	table.clear(self._connections)
end

return WeaponService
