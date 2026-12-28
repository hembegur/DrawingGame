--!strict

-- Replace these grants with server-provided entitlements when passes are enabled.
-- The client controls the editor UI only. Verify any paid rewards on the server.
export type Pass = "ToolsPlus" | "StampTool" | "PalettesPlus" | "MoreLayers"

local grants: { [Pass]: boolean } = {
	ToolsPlus = true,
	StampTool = true,
	PalettesPlus = true,
	MoreLayers = true,
}

return function(pass: Pass): boolean
	return grants[pass]
end
