--!strict
local ResearchService = {}
local EconomyService
local TECHS = {
	CPUOptimization = { Name = "CPU Optimization", Cost = 2500, Description = "+12% compute throughput." },
	EnterpriseInfrastructure = { Name = "Enterprise Infrastructure", Cost = 1800, Description = "Unlocks enterprise servers and core switches." },
	EnergyEfficiency = { Name = "Energy Efficiency", Cost = 3200, Description = "Raises utility capacity and cuts energy charges." },
	AdvancedCooling = { Name = "Advanced Cooling", Cost = 4000, Description = "Improves passive room cooling and unlocks liquid cooling." },
	NetworkOptimization = { Name = "Network Optimization", Cost = 3500, Description = "+700 base network capacity and lower latency." },
	ServerReliability = { Name = "Server Reliability", Cost = 5200, Description = "Improves availability and unlocks advanced compute." },
	AdvancedCompute = { Name = "Advanced Compute", Cost = 7500, Requires = "ServerReliability", Description = "Unlocks compute and GPU equipment." },
	GPUComputing = { Name = "GPU Computing", Cost = 12000, Requires = "AdvancedCompute", Description = "Unlocks GPU servers." },
	AIComputing = { Name = "AI Computing", Cost = 24000, Requires = "GPUComputing", Description = "Unlocks AI servers and AI client contracts." },
}

function ResearchService.Init(economyService)
	EconomyService = economyService
end

function ResearchService.List(player: Player)
	local profile = EconomyService.GetProfile(player)
	local result = {}
	if not profile then return result end
	for id, tech in TECHS do
		table.insert(result, { Id = id, Name = tech.Name, Cost = tech.Cost, Description = tech.Description, Owned = profile.Research[id] == true, Requires = tech.Requires })
	end
	table.sort(result, function(a, b) return a.Cost < b.Cost end)
	return result
end

function ResearchService.Purchase(player: Player, techId: any)
	if typeof(techId) ~= "string" or not TECHS[techId] then return false, "Unknown research." end
	local profile = EconomyService.GetProfile(player)
	local tech = TECHS[techId]
	if not profile then return false, "Profile is not ready." end
	if profile.Research[techId] then return false, "Research already completed." end
	if tech.Requires and not profile.Research[tech.Requires] then return false, "Research prerequisite is missing." end
	local paid, reason = EconomyService.TrySpend(player, tech.Cost)
	if not paid then return false, reason or "Research purchase failed." end
	profile.Research[techId] = true
	return true, tech.Name .. " research completed."
end

function ResearchService.IsUnlocked(profile, item)
	if item.Kind == "Cooling" and item.Tier and item.Tier >= 3 then
		return profile.Research.AdvancedCooling == true
	end
	local tier = item.Tier or 1
	if tier <= 1 then return true end
	if tier == 2 then return profile.Research.EnterpriseInfrastructure == true end
	if tier == 3 then return profile.Research.AdvancedCompute == true end
	if tier == 4 then return profile.Research.GPUComputing == true end
	return profile.Research.AIComputing == true
end

return ResearchService
