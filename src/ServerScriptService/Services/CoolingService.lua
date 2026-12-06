--!strict
local CoolingService = {}

function CoolingService.Calculate(items, research)
	local heat = 0
	local capacity = if research and research.AdvancedCooling then 900 else 600
	for _, item in items do
		local spec = item.Spec
		heat += math.max(0, spec.Heat or 0)
		if spec.CoolingCapacity then capacity += spec.CoolingCapacity end
	end
	local temperature = 22 + math.max(0, heat - capacity) * 0.006
	local efficiency = if temperature <= 30 then 1 else math.clamp(1 - (temperature - 30) * 0.035, 0.35, 1)
	return {
		Heat = heat,
		Capacity = capacity,
		Temperature = temperature,
		Efficiency = efficiency,
		Status = if temperature >= 45 then "CRITICAL" elseif temperature >= 35 then "HOT" else "NORMAL",
	}
end

return CoolingService
