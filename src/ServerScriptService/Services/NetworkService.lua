--!strict
local NetworkService = {}

function NetworkService.Calculate(items, research)
	local capacity = if research and research.NetworkOptimization then 1200 else 500
	local demand = 0
	local components = 0
	for _, item in items do
		local spec = item.Spec
		if spec.NetworkCapacity then
			capacity += spec.NetworkCapacity
			components += 1
		end
		if spec.Kind == "Server" then demand += spec.Network or 0 end
	end
	local utilization = if capacity > 0 then demand / capacity else 1
	return {
		Capacity = capacity,
		Demand = demand,
		Utilization = utilization,
		Efficiency = if demand <= capacity then 1 else math.clamp(capacity / math.max(demand, 1), 0, 1),
		LatencyMs = math.floor(5 + utilization * 20 + math.max(0, demand - capacity) * 0.01),
		Components = components,
	}
end

return NetworkService
