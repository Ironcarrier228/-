--!strict
local PowerService = {}

function PowerService.Calculate(items, research)
	local supply = if research and research.EnergyEfficiency then 1800 else 1500
	local load = 0
	local generators = 0
	local distribution = 0
	local ups = 0
	for _, item in items do
		local spec = item.Spec
		load += spec.Power or 0
		if spec.Kind == "Power" and item.ItemId == "Generator" then generators += spec.PowerCapacity or 0 end
		distribution += spec.GridCapacity or 0
		if item.ItemId == "UPS" then ups += spec.PowerCapacity or 0 end
	end
	local available = supply + distribution + generators
	return {
		GridCapacity = supply + distribution,
		Generation = generators,
		BackupCapacity = ups,
		Load = load,
		Capacity = available,
		Utilization = if available > 0 then load / available else 1,
		Efficiency = if load <= available then 1 else math.clamp(available / math.max(load, 1), 0, 1),
	}
end

return PowerService
