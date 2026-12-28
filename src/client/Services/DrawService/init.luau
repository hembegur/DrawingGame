--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local WeaponService = require(script.Parent.WeaponService)
local Cutout = require(script.Cutout)
local Outline = require(script.Outline)
local Eraser = require(script.Eraser)
local Painting = require(script.Painting)
local Pen = require(script.Pen)
local View = require(script.View)

local DrawService = {}
DrawService.__index = DrawService

export type DrawService = typeof(setmetatable({} :: {
	_weapons: WeaponService.WeaponService,
	_mode: View.Mode,
	_crop: Outline.Crop?,
	_previewItem: Cutout.Item?,
	_saved: Cutout.Item?,
	_length: number,
	_angle: number,
	_edge: Color3,
	_busy: boolean,
	_destroyed: boolean,
	_painting: Painting.Painting,
	_pen: Pen.Pen,
	_eraser: Eraser.Eraser,
	_erasing: boolean,
	_view: View.View,
	_pointer: InputObject?,
	_last: Vector2?,
	_connections: { RBXScriptConnection },
	_touchControls: boolean?,
}, DrawService))

function DrawService.new(weapons: WeaponService.WeaponService): DrawService
	local view = View.new()
	return setmetatable({
		_weapons = weapons,
		_mode = "Draw" :: View.Mode,
		_crop = nil,
		_previewItem = nil,
		_saved = nil,
		_length = 4,
		_angle = 0,
		_edge = view.Inks[2],
		_busy = false,
		_destroyed = false,
		_painting = Painting.new(),
		_pen = Pen.new(view.Inks[1], view.Radii[2]),
		_eraser = Eraser.new(view.Radii[3]),
		_erasing = false,
		_view = view,
		_pointer = nil,
		_last = nil,
		_connections = {} :: { RBXScriptConnection },
		_touchControls = nil,
	}, DrawService)
end

function DrawService._refresh(self: DrawService)
	if self._mode ~= "Draw" then
		local view = self._view
		view.Refresh(false, 0, self._edge, false, false)
		view.Length.Text = `Size: {self._length} st`
		view.Rotate.Text = `Turn: {self._angle}°`
		local crop = self._crop
		if crop then
			local position = (crop.Origin + crop.Grip) / self._painting.Image.Size
			view.Marker.Position = UDim2.fromScale(position.X, position.Y)
			if self._previewItem and self._mode == "Preview" then
				Cutout.adjust(self._previewItem, crop, self._length, self._angle, self._edge)
			end
		end
		return
	end
	local radius = if self._erasing then self._eraser.Radius else self._pen.Radius
	self._view.Refresh(self._erasing, radius, self._pen.Color, self._painting:CanUndo(), self._painting:CanRedo())
end

function DrawService._finish(self: DrawService)
	self._pointer = nil
	self._last = nil
end

function DrawService._show(self: DrawService, mode: View.Mode)
	self:_finish()
	self._mode = mode
	self._view.Show(mode, self._saved ~= nil)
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

function DrawService._discard(self: DrawService, includeSaved: boolean)
	if includeSaved and self._saved then
		Cutout.destroy(self._saved)
		self._saved = nil
	end
	if self._previewItem then
		Cutout.destroy(self._previewItem)
		self._previewItem = nil
	end
end

function DrawService._preview(self: DrawService)
	local crop = self._crop
	if not crop then return end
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
	local item, message = Cutout.create(self._painting.Image, crop)
	self._busy = false
	if self._destroyed then
		if item then Cutout.destroy(item) end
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

function DrawService._sample(self: DrawService, input: InputObject)
	local canvas = self._view.Canvas
	local offset = Vector2.new(input.Position.X, input.Position.Y) - canvas.AbsolutePosition
	local size = canvas.AbsoluteSize
	if offset.X < 0 or offset.Y < 0 or offset.X >= size.X or offset.Y >= size.Y then
		-- Don't connect points across an excursion outside the paper.
		self._last = nil
		return
	end

	if self._mode == "Grip" and self._crop then
		local crop = self._crop
		local localPoint = offset / size * self._painting.Image.Size - crop.Origin
		crop.Grip = Vector2.new(math.clamp(localPoint.X, 0, crop.Size.X), math.clamp(localPoint.Y, 0, crop.Size.Y))
		self:_refresh()
		return
	end

	local point = offset / size * (self._painting.Image.Size - Vector2.one)
	local last = self._last or point
	if self._erasing then
		self._eraser:Draw(self._painting, last, point)
	else
		self._pen:Draw(self._painting, last, point)
	end
	self._last = point
end

function DrawService.Start(self: DrawService)
	local view = self._view
	local painting = self._painting
	local connections = self._connections

	local function action(button: TextButton, callback: () -> ())
		-- These connections belong to the GUI and disconnect with its destruction.
		button.Activated:Connect(function()
			if self._busy then return end
			view.Notice.Visible = false
			self:_finish()
			callback()
			if not self._destroyed then self:_refresh() end
		end)
	end

	action(view.Create, function()
		self._crop = Outline.crop(painting.Image)
		if self._crop then
			self:_show("Grip")
		else
			self:_notice("Draw something first.")
		end
	end)
	action(view.Back, function()
		if self._mode == "Preview" then
			self:_discard(false)
			self:_show("Grip")
		else
			self:_show("Draw")
		end
	end)
	local function hold()
		local item = self._saved
		if item and Players.LocalPlayer.Character then
			self._weapons:Equip(item)
			self:_show("Hold")
		end
	end
	action(view.Hold, hold)
	action(view.Proceed, function()
		if self._mode == "Grip" then
			self:_preview()
		elseif self._previewItem then
			if self._saved then Cutout.destroy(self._saved) end
			self._saved = self._previewItem
			self._previewItem = nil
			hold()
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
	action(view.Rotate, function()
		self._angle = (self._angle + 45) % 360
	end)
	table.insert(connections, Players.LocalPlayer.CharacterRemoving:Connect(function()
		self:_discard(true)
		self:_show("Draw")
	end))

	action(view.Pen, function()
		self._erasing = false
	end)
	action(view.Eraser, function()
		self._erasing = true
	end)
	for i, button in ipairs(view.Colors) do
		action(button, function()
			if self._mode == "Draw" then
				self._pen.Color = view.Inks[i]
				self._erasing = false
			else
				self._edge = view.Inks[i]
			end
		end)
	end
	for i, button in ipairs(view.Sizes) do
		action(button, function()
			if self._erasing then
				self._eraser.Radius = view.Radii[i]
			else
				self._pen.Radius = view.Radii[i]
			end
		end)
	end
	action(view.Undo, function()
		painting:Undo()
	end)
	action(view.Redo, function()
		painting:Redo()
	end)
	action(view.Clear, function()
		painting:Clear()
	end)

	view.Canvas.ImageContent = Content.fromObject(painting.Image)
	view.Canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		self:_finish()
	end)
	view.Canvas.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if self._busy or self._pointer or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch) then
			return
		end
		self._pointer = input
		view.Notice.Visible = false
		if self._mode == "Draw" then
			painting:BeginStroke()
		end
		self:_sample(input)
		self:_refresh()
	end)

	-- Mouse movement is a separate object. Touch keeps its identity until release.
	table.insert(connections, UserInputService.InputChanged:Connect(function(input)
		local pointer = self._pointer
		if not pointer then
			return
		end
		if pointer.UserInputType == Enum.UserInputType.Touch then
			if input ~= pointer then
				return
			end
		elseif input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		self:_sample(input)
	end))

	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		local pointer = self._pointer
		if pointer and (pointer == input or (
			pointer.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseButton1
		)) then
			self:_finish()
		end
	end))
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
		self:_finish()
	end))
	table.insert(connections, GuiService.MenuOpened:Connect(function()
		self:_finish()
	end))

	self:_refresh()
	self._touchControls = GuiService.TouchControlsEnabled
	GuiService.TouchControlsEnabled = false
	view.Screen.Enabled = true
end

function DrawService.Destroy(self: DrawService)
	self:_finish()
	for _, connection in ipairs(self._connections) do
		connection:Disconnect()
	end
	table.clear(self._connections)
	if self._touchControls ~= nil then
		GuiService.TouchControlsEnabled = self._touchControls
		self._touchControls = nil
	end
	self._destroyed = true
	self:_discard(true)
	self._view.Screen:Destroy()
	self._painting:Destroy()
end

return DrawService
