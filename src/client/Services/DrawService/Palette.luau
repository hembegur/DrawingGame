--!nonstrict
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local Access = require(script.Parent.Access)
local Raster = require(script.Parent.Raster)

local Palette = {}
Palette.__index = Palette

function Palette.new(view, brush)
	local h, s, v = brush.Color:ToHSV()
	return setmetatable({
		View = view,
		Brush = brush,
		Hue = h,
		Saturation = s,
		Value = v,
		Tab = "Tones",
		Recent = {},
		Variants = {},
	}, Palette)
end

function Palette:Remember()
	local recent = self.Recent
	local color = self.Brush.Color
	local index = table.find(recent, color)
	if index then
		table.remove(recent, index)
	end
	table.insert(recent, 1, color)
	if #recent > 8 then
		table.remove(recent)
	end
end

function Palette:Choose(color)
	self.Brush.Color = color
	local h, s, v = color:ToHSV()
	if s > 0 then
		self.Hue = h
	end
	self.Saturation, self.Value = s, v
	self:Remember()
end

function Palette:Refresh()
	local view = self.View
	local body, page = view.Body, view.Root.Colors.Page
	local color = self.Brush.Color
	body.Color.Chip.BackgroundColor3 = color
	body.Color.Text = "      #" .. string.upper(color:ToHex()) .. "  ›"
	view.Root.Rail.Color.Chip.BackgroundColor3 = color
	local white = Color3.new(1, 1, 1)
	local purple = Color3.fromHex("6849E8")
	local soft = Color3.fromHex("F1EFFF")
	for i, ink in view.Inks do
		body.Palette["Ink" .. i].BackgroundColor3 = if color == ink then Color3.fromHex("BCADFE") else white
	end
	if view.Panel ~= "Colors" then
		return
	end
	page.SV.BackgroundColor3 = Color3.fromHSV(self.Hue, 1, 1)
	page.SV.Cursor.Position = UDim2.fromScale(self.Saturation, 1 - self.Value)
	page.Hue.Cursor.Position = UDim2.fromScale(self.Hue, 0.5)
	page.Gray.Cursor.Position = UDim2.fromScale(self.Value, 0.5)
	local plus = Access("PalettesPlus")
	for _, name in { "Tones", "Pastels", "Recent" } do
		local t = page[name]
		t.Visible = plus
		t.TextColor3 = if name == self.Tab then white else purple
		t.BackgroundColor3 = if name == self.Tab then purple else soft
	end
	for i = 1, 8 do
		local value
		if self.Tab == "Tones" then
			local t = (i - 1) / 7
			value = if t < 0.5 then color:Lerp(Color3.new(), 0.86 - t * 1.72) else color:Lerp(white, t * 1.72 - 0.86)
		elseif self.Tab == "Pastels" then
			value = Color3.fromHSV((i - 1) / 8, 0.28, 1)
		else
			value = self.Recent[i]
		end
		self.Variants[i] = value
		local swatch = page["Extra" .. i]
		swatch.Visible = plus and value ~= nil
		if value then
			swatch.Dot.BackgroundColor3 = value
		end
	end
	page.Empty.Visible = plus and self.Tab == "Recent" and #self.Recent == 0
end

function Palette:LoadAvatar()
	if self.Avatar or self.Loading then
		return
	end
	self.Loading = true
	local page = self.View.Root.Reference.Page
	page.Message.Text = "Loading your avatar…"
	task.spawn(function()
		local uri = "rbxthumb://type=Avatar&id=" .. Players.LocalPlayer.UserId .. "&w=420&h=420"
		local ok, image = pcall(function()
			return AssetService:CreateEditableImageAsync(Content.fromUri(uri))
		end)
		self.Loading = false
		if self.Destroyed then
			if ok and image then
				image:Destroy()
			end
			return
		end
		if not ok or not image then
			page.Message.Text = "Avatar unavailable. Reopen to retry."
			return
		end
		self.Avatar = image
		page.Portrait.ImageContent = Content.fromObject(image)
		page.Message.Text = "Tap the avatar to sample a color."
	end)
end

function Palette:Bind(action, drag, onPick)
	local view = self.View
	local page, avatar = view.Root.Colors.Page, view.Root.Reference.Page
	local function pick(color)
		self:Choose(color)
		onPick()
	end
	for i, ink in view.Inks do
		action(view.Body.Palette["Ink" .. i], function()
			pick(ink)
		end)
		action(page["Extra" .. i], function()
			if Access("PalettesPlus") and self.Variants[i] then
				pick(self.Variants[i])
			end
		end)
	end
	for _, tab in { "Tones", "Pastels", "Recent" } do
		action(page[tab], function()
			self.Tab = tab
		end)
	end
	for _, key in { "SV", "Hue", "Gray" } do
		drag(page[key], function(p)
			if key == "SV" then
				self.Saturation, self.Value = p.X, 1 - p.Y
			elseif key == "Hue" then
				self.Hue = p.X
			else
				self.Saturation, self.Value = 0, p.X
			end
			self.Brush.Color = Color3.fromHSV(self.Hue, self.Saturation, self.Value)
			onPick()
		end, function()
			self:Remember()
		end)
	end
	action(page.Done, function()
		view:Open(nil)
	end)
	action(page.Avatar, function()
		view:Open("Reference")
		self:LoadAvatar()
	end)
	action(avatar.Back, function()
		view:Open("Colors")
	end)
	drag(avatar.Portrait, function(p)
		local image = self.Avatar
		if not image then
			return
		end
		local point = p * (image.Size - Vector2.one)
		local pos = Vector2.new(math.round(point.X), math.round(point.Y))
		local pixel = buffer.readu32(image:ReadPixelsBuffer(pos, Vector2.one), 0)
		if bit32.rshift(pixel, 24) > 0 then
			pick(Raster.color(pixel))
			avatar.Message.Text = "Picked #" .. string.upper(self.Brush.Color:ToHex())
		end
	end)
end

function Palette:Destroy()
	self.Destroyed = true
	if self.Avatar then
		self.Avatar:Destroy()
	end
end

return Palette
