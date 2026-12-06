--!strict
local EmployeeService = {}
local EconomyService
local ROLES = {
	SystemAdministrator = { Name = "System administrator", HireCost = 700, Salary = 140, Skill = 1 },
	NetworkEngineer = { Name = "Network engineer", HireCost = 1100, Salary = 190, Skill = 1 },
	Electrician = { Name = "Electrician", HireCost = 900, Salary = 165, Skill = 1 },
	CoolingEngineer = { Name = "Cooling engineer", HireCost = 1000, Salary = 175, Skill = 1 },
	SecurityStaff = { Name = "Security staff", HireCost = 500, Salary = 95, Skill = 1 },
	MaintenanceTechnician = { Name = "Maintenance technician", HireCost = 650, Salary = 125, Skill = 1 },
}

function EmployeeService.Init(economyService)
	EconomyService = economyService
end

function EmployeeService.List(player: Player)
	local profile = EconomyService.GetProfile(player)
	local result = {}
	if not profile then return result end
	for roleId, role in ROLES do
		table.insert(result, { Id = roleId, Name = role.Name, HireCost = role.HireCost, Salary = role.Salary, Count = profile.Employees[roleId] or 0 })
	end
	table.sort(result, function(a, b) return a.HireCost < b.HireCost end)
	return result
end

function EmployeeService.Hire(player: Player, roleId: any)
	if typeof(roleId) ~= "string" or not ROLES[roleId] then return false, "Unknown staff role." end
	local profile = EconomyService.GetProfile(player)
	if not profile then return false, "Profile is not ready." end
	local total = 0
	for _, count in profile.Employees do total += count end
	if total >= 12 then return false, "Staff capacity reached (12)." end
	local role = ROLES[roleId]
	local paid, reason = EconomyService.TrySpend(player, role.HireCost)
	if not paid then return false, reason or "Hiring failed." end
	profile.Employees[roleId] = (profile.Employees[roleId] or 0) + 1
	return true, role.Name .. " hired. Payroll: $" .. tostring(role.Salary) .. " per billing cycle."
end

function EmployeeService.GetEffects(player: Player)
	local profile = EconomyService.GetProfile(player)
	local counts = profile and profile.Employees or {}
	local effects = { Reliability = 0, Cooling = 0, Network = 0, Power = 0, Maintenance = 0, Payroll = 0 }
	for roleId, count in counts do
		local role = ROLES[roleId]
		if role and count > 0 then
			effects.Payroll += role.Salary * count
			if roleId == "SystemAdministrator" then effects.Reliability += 0.008 * count end
			if roleId == "NetworkEngineer" then effects.Network += 350 * count end
			if roleId == "Electrician" then effects.Power += 250 * count end
			if roleId == "CoolingEngineer" then effects.Cooling += 900 * count end
			if roleId == "MaintenanceTechnician" then effects.Maintenance += 0.006 * count end
		end
	end
	return effects
end

return EmployeeService
