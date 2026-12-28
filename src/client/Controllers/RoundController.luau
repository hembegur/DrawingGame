--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Round = require(ReplicatedStorage.Shared.Round)

local RoundController = {}
RoundController.__index = RoundController

export type RoundController = typeof(setmetatable({} :: {
	_state: Instance,
	_connection: RBXScriptConnection?,
}, RoundController))

function RoundController.new(state: Instance): RoundController
	return setmetatable({ _state = state, _connection = nil }, RoundController)
end

function RoundController.Start(self: RoundController)
	local function onPhaseChanged()
		local phase = self._state:GetAttribute(Round.PhaseAttribute)
		if phase then
			print(`[DrawingGame] Round phase: {phase}`)
		end
	end

	-- Subscribe first so late joiners also see the current phase.
	self._connection = self._state:GetAttributeChangedSignal(Round.PhaseAttribute):Connect(onPhaseChanged)
	onPhaseChanged()
end

function RoundController.Destroy(self: RoundController)
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

return RoundController
