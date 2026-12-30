--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponService = require(script.Parent.WeaponService)
local Cutout = require(ReplicatedStorage.Shared.Drawing.Cutout)
local Outline = require(ReplicatedStorage.Shared.Drawing.Outline)
local Editor = require(script.Editor)
local Painting = require(script.Painting)
local View = require(script.View)

local DrawService = {}
DrawService.__index = DrawService

export type DrawService = typeof(setmetatable(
	{} :: {
		_weapons: WeaponService.WeaponService,
		_mode: View.Mode,
		_crop: Outline.Crop?,
		_previewItem: Cutout.Item?,
		_saved: { [string]: boolean },
		_extras: { [string]: Cutout.Artwork },
		_length: number,
		_angle: number,
		_sideAngle: number,
		_edge: Color3?,
		_busy: boolean,
		_destroyed: boolean,
		_painting: Painting.Painting,
		_editor: Editor.Editor,
		_view: View.View,
		_connections: { RBXScriptConnection },
		_touchControls: boolean?,
	},
	DrawService
))

function DrawService.new(weapons: WeaponService.WeaponService): DrawService
	local view = View.new()
	local self = setmetatable({
		_weapons = weapons,
		_mode = "Choose" :: View.Mode,
		_crop = nil,
		_previewItem = nil,
		_saved = {} :: { [string]: boolean },
		_extras = {} :: { [string]: Cutout.Artwork },
		_length = 4,
		_angle = 0,
		_sideAngle = 0,
		_edge = nil,
		_busy = false,
		_destroyed = false,
		_painting = Painting.new(),
		_view = view,
		_connections = {} :: { RBXScriptConnection },
		_touchControls = nil,
	}, DrawService) :: DrawService
	self._editor = Editor.new(view, self._painting, function(message: string)
		self:_notice(message)
	end)
	return self
end

function DrawService._refresh(self: DrawService)
	self._editor:Refresh()
	if self._mode ~= "Draw" then
		local view = self._view
		view:Edge(self._edge)
		view.Length.Text = `Size: {self._length} st`
		view:Rotation(self._angle, self._sideAngle)
		local crop = self._crop
		if crop then
			local position = (crop.Origin + crop.Grip) / self._painting.Image.Size
			view.Marker.Position = UDim2.fromScale(position.X, position.Y)
			if self._previewItem and self._mode == "Preview" then
				Cutout.adjust(self._previewItem, self._length, self._angle, self._sideAngle, self._edge)
			end
		end
	end
end

function DrawService._show(self: DrawService, mode: View.Mode)
	self._editor:Finish()
	self._painting:Deselect()
	self._mode = mode
	self._view:Show(mode, self._saved[self._view.Weapon] == true)
	if self._touchControls ~= nil then
		GuiService.TouchControlsEnabled = mode == "Hold" and self._touchControls
	end
	self:_refresh()
end

function DrawService._notice(self: DrawService, message: string)
	local label = self._view.Notice
	label.Text = message
	label.Visible = true
	task.delay(3, function()
		if label.Parent and label.Text == message then
			label.Visible = false
		end
	end)
end

function DrawService._page(self: DrawService, name: string): boolean
	local view, painting = self._view, self._painting
	if name == view.Page then return true end
	painting:Deselect()
	painting:Flush()
	if view.Page == "Arrow" or view.Page == "Trap" then
		local crop = Outline.crop(painting.Image)
		self._extras[view.Page] = if crop then {
			Size = crop.Size,
			Pixels = painting.Image:ReadPixelsBuffer(crop.Origin, crop.Size),
		} else nil
	end
	if not painting:Switch(name) then
		self:_notice("Not enough memory to open that drawing.")
		return false
	end
	view.Canvas.ImageContent = Content.fromObject(painting.Image)
	view.Page = name
	self._crop = nil
	return true
end

function DrawService._discardPreview(self: DrawService)
	if self._previewItem then
		Cutout.destroy(self._previewItem)
		self._previewItem = nil
	end
end

function DrawService._preview(self: DrawService)
	local crop = self._crop
	if not crop then
		return
	end
	local player = Players.LocalPlayer
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not humanoid or humanoid.Health <= 0 or not backpack then
		self:_notice("Wait for your character to spawn, then try again.")
		return
	end

	self._busy = true
	local previewText = self._view.Proceed.Text
	self._view.Proceed.Text = "Building…"
	local item, message = Cutout.preview({
		Size = crop.Size,
		Grip = crop.Grip,
		Pixels = self._painting.Image:ReadPixelsBuffer(crop.Origin, crop.Size),
		Length = self._length,
		Angle = self._angle,
		SideAngle = self._sideAngle,
		Edge = self._edge,
	})
	self._busy = false
	if self._destroyed then
		if item then
			Cutout.destroy(item)
		end
		return
	end
	self._view.Proceed.Text = previewText
	if not item then
		self:_notice(message or "Unable to build this drawing.")
		return
	end
	if character ~= player.Character or humanoid.Health <= 0 or not backpack.Parent then
		Cutout.destroy(item)
		self:_notice("Try again after respawning.")
		return
	end

	self._previewItem = item
	self:_show("Preview")
	item.Tool.Parent = backpack
	humanoid:EquipTool(item.Tool)
end

function DrawService._submit(self: DrawService)
	local item, character = self._previewItem, Players.LocalPlayer.Character
	if not item or not character then return end
	self._busy = true
	local button = self._view.Proceed
	local caption = button.Text
	button.Text = "Sharing…"
	local ok, accepted, message = pcall(function()
		local weapon = self._view.Weapon
		local extras = if weapon == "Crossbow" then self._extras else {}
		return ReplicatedStorage.SubmitDrawing:InvokeServer(character, item.Drawing, weapon, extras.Arrow, extras.Trap)
	end)
	self._busy = false
	if self._destroyed or self._previewItem ~= item or Players.LocalPlayer.Character ~= character then return end
	button.Text = caption
	if not ok or not accepted then
		self:_notice(message or "Couldn't share the weapon. Try again.")
		return
	end
	self:_discardPreview()
	self._saved[self._view.Weapon] = true
	self._weapons:Equip(self._view.Weapon)
	self:_show("Hold")
end

function DrawService.Start(self: DrawService)
	local view = self._view
	local painting = self._painting
	local connections = self._connections

	local function perform(callback: () -> ())
		if self._busy then
			return
		end
		view.Notice.Visible = false
		self._editor:Finish()
		callback()
		if not self._destroyed then
			self:_refresh()
		end
	end
	local function action(button: TextButton, callback: () -> ())
		button.Activated:Connect(function()
			perform(callback)
		end)
	end

	for _, name in { "Sword", "Crossbow" } do
		action(view.Inventory.Panel[name], function()
			if not self:_page(name) then return end
			view.Weapon = name
			self:_show("Draw")
			if name == "Crossbow" then self:_notice("Leave Arrow or Trap blank to use the default.") end
		end)
	end
	action(view.Tabs.Weapons, function()
		self:_show("Choose")
	end)
	for _, tab in { "Main", "Arrow", "Trap" } do
		action(view.Tabs[tab], function()
			if not self:_page(if tab == "Main" then view.Weapon else tab) then return end
			self:_show("Draw")
			if tab == "Arrow" then
				self:_notice("Draw the arrow pointing up, or leave blank for the default.")
			elseif tab == "Trap" then
				self:_notice("Draw the trap from above, or leave blank for the default.")
			end
		end)
	end
	action(view.Create, function()
		if not self:_page(view.Weapon) then return end
		self:_show("Draw")
		painting:Deselect()
		painting:Flush()
		self._crop = Outline.crop(painting.Image)
		if self._crop then
			self._edge = nil
			self:_show("Grip")
		else
			self:_notice("Draw something first.")
		end
	end)
	action(view.Back, function()
		if self._mode == "Preview" then
			self:_discardPreview()
			self:_show("Grip")
		else
			self:_show("Draw")
		end
	end)
	action(view.Hold, function()
		if self._saved[view.Weapon] and Players.LocalPlayer.Character then
			self._weapons:Equip(self._view.Weapon)
			self:_show("Hold")
		end
	end)
	action(view.Proceed, function()
		if self._mode == "Grip" then
			self:_preview()
		elseif self._mode == "Preview" then
			self:_submit()
		end
	end)
	action(view.Reopen, function()
		-- Keep the last confirmed snapshot available until the next Equip.
		self._weapons:Stow()
		self:_show("Draw")
	end)
	action(view.Length, function()
		self._length = if self._length >= 6 then 2 else self._length + 1
	end)
	table.insert(
		connections,
		Players.LocalPlayer.CharacterRemoving:Connect(function()
			table.clear(self._saved)
			self:_discardPreview()
			self:_show("Choose")
		end)
	)

	for i, color in view.Inks do
		action(view.Edges[i], function()
			self._edge = if self._edge == color then nil else color
		end)
	end
	self._editor:Bind(action, perform, connections, function(point: Vector2)
		local crop = self._crop
		if not crop or self._busy then
			return
		end
		local p = point - crop.Origin
		crop.Grip = Vector2.new(math.clamp(p.X, 0, crop.Size.X), math.clamp(p.Y, 0, crop.Size.Y))
		self:_refresh()
	end, function(control: TextButton, degrees: number)
		if self._busy then return end
		if control == view.Rotate then
			self._angle = degrees
		else
			self._sideAngle = degrees
		end
		self:_refresh()
	end)

	self:_refresh()
	self._touchControls = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false
	view.Screen.Enabled = true
end

function DrawService.Destroy(self: DrawService)
	self._editor:Destroy()
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self._touchControls ~= nil then
		GuiService.TouchControlsEnabled = self._touchControls
		self._touchControls = nil
	end
	self._destroyed = true
	self:_discardPreview()
	self._view.Screen:Destroy()
	self._painting:Destroy()
end

return DrawService
