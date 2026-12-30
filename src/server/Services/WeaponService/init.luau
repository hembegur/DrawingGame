--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Cutout = require(ReplicatedStorage.Shared.Drawing.Cutout)
local Raster = require(ReplicatedStorage.Shared.Drawing.Raster)
local Sword = require(script.Weapons.Sword)
local remote = ReplicatedStorage.SwordAction
local submit = ReplicatedStorage.SubmitDrawing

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

local function inRange(value: unknown, low: number, high: number): boolean
	return typeof(value) == "number" and value >= low and value <= high
end

local function validDrawing(drawing: Cutout.Drawing): boolean
	local size, grip, edge = drawing.Size, drawing.Grip, drawing.Edge
	return typeof(size) == "Vector2" and size.X % 1 == 0 and size.Y % 1 == 0
		and inRange(size.X, 1, Raster.MaxSize.X) and inRange(size.Y, 1, Raster.MaxSize.Y)
		and typeof(drawing.Pixels) == "buffer" and buffer.len(drawing.Pixels) == size.X * size.Y * 4
		and typeof(grip) == "Vector2" and inRange(grip.X, 0, size.X) and inRange(grip.Y, 0, size.Y)
		and inRange(drawing.Length, 2, 6) and drawing.Length % 1 == 0
		and inRange(drawing.Angle, 0, 360) and inRange(drawing.SideAngle, 0, 360)
		and (edge == nil or (typeof(edge) == "Color3"
			and inRange(edge.R, 0, 1) and inRange(edge.G, 0, 1) and inRange(edge.B, 0, 1)))
end

function WeaponService._submit(self: WeaponService, player: Player, owner: unknown, data: unknown): (boolean, string?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or owner ~= character or not humanoid or humanoid.Health <= 0 then
		return false, "Wait for your character to spawn, then try again."
	end
	if typeof(data) ~= "table" or not validDrawing(data :: Cutout.Drawing) then
		return false, "Invalid drawing. Try creating the tool again."
	end
	local weapon = self._weapons[player]
	if not weapon or weapon.Character ~= character then
		self:_clear(player)
		weapon = Sword.new(character)
		self._weapons[player] = weapon
	end
	return weapon:Submit(data :: Cutout.Drawing, humanoid)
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
	if not character or not weapon or weapon.Character ~= character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then return end

	if action == "Equip" then
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not backpack then return end
		weapon:Equip(player, humanoid, backpack)
	else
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
	submit.OnServerInvoke = function(player, character, data)
		return self:_submit(player, character, data)
	end
	table.insert(self._connections, remote.OnServerEvent:Connect(function(player, action)
		self:_request(player, action)
	end))
end

function WeaponService.Destroy(self: WeaponService)
	submit.OnServerInvoke = nil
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
