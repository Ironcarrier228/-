--!strict
local EventService = {}
local EconomyService
local ContractService
local schedules: {[number]: number} = {}
local active: {[number]: any} = {}
local EVENTS = {
	{ Id = "GridStress", Name = "Utility grid stress", Duration = 35, GridMultiplier = 0.72, Message = "Utility load is restricted. Generators and UPS reduce the impact." },
	{ Id = "HeatWave", Name = "Regional heat wave", Duration = 40, AmbientDelta = 7, Message = "Outdoor temperature is elevated; cooling headroom is reduced." },
	{ Id = "EnergySpike", Name = "Wholesale energy price spike", Duration = 45, EnergyMultiplier = 1.45, Message = "Electricity is temporarily more expensive." },
	{ Id = "DemandSurge", Name = "Cloud demand surge", Duration = 45, ContractMultiplier = 1.2, Message = "Clients are paying a temporary premium for active contracts." },
}

function EventService.Init(economyService, contractService)
	EconomyService = economyService
	ContractService = contractService
end

function EventService.Tick(player: Player, now: number)
	local profile = EconomyService.GetProfile(player)
	if not profile then return nil end
	if schedules[player.UserId] == nil then schedules[player.UserId] = now + 90 end
	local event = active[player.UserId]
	if event and now >= event.EndsAt then
		active[player.UserId] = nil
		event = nil
	end
	if not event and now >= (schedules[player.UserId] or 0) then
		local chosen = EVENTS[math.random(1, #EVENTS)]
		event = table.clone(chosen)
		event.EndsAt = now + chosen.Duration
		active[player.UserId] = event
		schedules[player.UserId] = event.EndsAt + math.random(75, 130)
		table.insert(profile.EventLog, 1, { Name = event.Name, Message = event.Message, At = os.time() })
		while #profile.EventLog > 20 do table.remove(profile.EventLog) end
		EconomyService.MarkDirty(player)
	end
	return event
end

function EventService.RemovePlayer(player: Player)
	active[player.UserId] = nil
	schedules[player.UserId] = nil
end

return EventService
