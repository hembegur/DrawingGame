--!strict

local Application = {}
Application.__index = Application

-- Each component has its own concrete self type.
export type Component = {
	Start: (self: any) -> (),
	Destroy: (self: any) -> (),
}

export type Application = typeof(setmetatable({} :: {
	_components: { Component },
}, Application))

function Application.Destroy(self: Application)
	local components = self._components
	self._components = {}

	-- Dependents release their connections before their dependencies go away.
	for i = #components, 1, -1 do
		local component = components[i]
		local ok, message = pcall(component.Destroy, component)
		if not ok then
			warn(`Failed to destroy component {i}: {message}`)
		end
	end
end

function Application.start(components: { Component }): Application
	local self = setmetatable({ _components = table.clone(components) }, Application)

	for i, component in ipairs(self._components) do
		local ok, message = pcall(component.Start, component)

		if not ok then
			self:Destroy()
			error(`Failed to start component {i}: {message}`, 0)
		end
	end

	return self
end

return Application
