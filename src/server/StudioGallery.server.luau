--!strict

-- The looping display is for Studio only. Movesets use the inactive originals.
if not game:GetService("RunService"):IsStudio() then
	local gallery = workspace:FindFirstChild("PixelFX")
	if gallery and gallery:GetAttribute("PixelGallery") then
		gallery:Destroy()
	end
end
