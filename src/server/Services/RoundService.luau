--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Round = require(ReplicatedStorage.Shared.Round)

local RoundService = {}
RoundService.__index = RoundService

export type RoundService = typeof(setmetatable({} :: {
	_state: Instance,
}, RoundService))

function RoundService.new(state: Instance): RoundService
	return setmetatable({ _state = state }, RoundService)
end

function RoundService.SetPhase(self: RoundService, phase: Round.Phase)
	self._state:SetAttribute(Round.PhaseAttribute, phase)
end

function RoundService.Start(self: RoundService)
	self:SetPhase("Waiting")
end

function RoundService.Destroy(self: RoundService)
	self._state:SetAttribute(Round.PhaseAttribute, nil)
end

return RoundService
