--!nonstrict
local Access = require(script.Parent.Access)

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
		Tab = "Recent",
		Recent = { brush.Color },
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
	local body = view.Body
	local color = self.Brush.Color
	body.Color.Chip.BackgroundColor3 = color
	body.Color.Text = "      #" .. string.upper(color:ToHex())
	local white = Color3.new(1, 1, 1)
	local purple = Color3.fromHex("6849E8")
	local soft = Color3.fromHex("F1EFFF")
	for i, ink in view.Inks do
		body.Palette["Ink" .. i].BackgroundColor3 = if color == ink then Color3.fromHex("BCADFE") else white
	end
	body.SV.BackgroundColor3 = Color3.fromHSV(self.Hue, 1, 1)
	body.SV.Cursor.Position = UDim2.fromScale(self.Saturation, 1 - self.Value)
	body.Hue.Cursor.Position = UDim2.fromScale(self.Hue, 0.5)
	body.Gray.Cursor.Position = UDim2.fromScale(self.Value, 0.5)
	local plus = Access("PalettesPlus")
	for _, name in { "Tones", "Pastels", "Recent" } do
		local t = body[name]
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
		local swatch = body["Extra" .. i]
		swatch.Visible = plus
		swatch.Interactable = value ~= nil
		swatch.Dot.BackgroundColor3 = value or soft
	end
end

function Palette:Bind(action, drag, onPick)
	local view = self.View
	local body = view.Body
	local function pick(color)
		self:Choose(color)
		onPick()
	end
	for i, ink in view.Inks do
		action(body.Palette["Ink" .. i], function()
			pick(ink)
		end)
		action(body["Extra" .. i], function()
			if Access("PalettesPlus") and self.Variants[i] then
				pick(self.Variants[i])
			end
		end)
	end
	for _, tab in { "Tones", "Pastels", "Recent" } do
		action(body[tab], function()
			self.Tab = tab
		end)
	end
	for _, key in { "SV", "Hue", "Gray" } do
		drag(body[key], function(p)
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
end

return Palette
