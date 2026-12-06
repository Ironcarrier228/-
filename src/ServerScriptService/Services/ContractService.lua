--!strict
local HttpService = game:GetService("HttpService")
local ContractService = {}
local EconomyService
local OFFER_TEMPLATES = {
	{ Type = "Small Business", Name = "Local Retail Website", CPU = 80, RAM = 8, Storage = 100, Bandwidth = 80, Reliability = 0.90, Availability = 0.95, Reward = 220 },
	{ Type = "Web Hosting", Name = "Managed Hosting Batch", CPU = 240, RAM = 32, Storage = 900, Bandwidth = 300, Reliability = 0.94, Availability = 0.97, Reward = 520 },
	{ Type = "Enterprise", Name = "Regional Finance Platform", CPU = 700, RAM = 128, Storage = 1800, Bandwidth = 700, Reliability = 0.975, Availability = 0.99, Reward = 1400 },
	{ Type = "Cloud Provider", Name = "Burst Cloud Cluster", CPU = 1400, RAM = 192, Storage = 2500, Bandwidth = 1400, Reliability = 0.97, Availability = 0.985, Reward = 2600 },
	{ Type = "AI Company", Name = "Model Training Pool", CPU = 2000, RAM = 320, Storage = 3000, Bandwidth = 1600, Reliability = 0.965, Availability = 0.98, Reward = 4200 },
}

function ContractService.Init(economyService)
	EconomyService = economyService
end

function ContractService.EnsureOffers(player: Player)
	local profile = EconomyService.GetProfile(player)
	if not profile then return {} end
	if #profile.Offers == 0 then
		for _, template in OFFER_TEMPLATES do
			local offer = table.clone(template)
			offer.Id = HttpService:GenerateGUID(false)
			offer.Penalty = math.floor(template.Reward * 0.4)
			table.insert(profile.Offers, offer)
		end
		EconomyService.MarkDirty(player)
	end
	return profile.Offers
end

function ContractService.Accept(player: Player, offerId: any)
	if typeof(offerId) ~= "string" then return false, "Invalid contract." end
	local profile = EconomyService.GetProfile(player)
	if not profile then return false, "Profile is not ready." end
	if #profile.Contracts >= 3 then return false, "You can operate up to three contracts at once." end
	for index, offer in profile.Offers do
		if offer.Id == offerId then
			table.remove(profile.Offers, index)
			offer.StartedAt = os.time()
			table.insert(profile.Contracts, offer)
			EconomyService.MarkDirty(player)
			return true, "Contract accepted: " .. offer.Name
		end
	end
	return false, "Offer expired or not found."
end

function ContractService.Decline(player: Player, offerId: any)
	local profile = EconomyService.GetProfile(player)
	if not profile or typeof(offerId) ~= "string" then return false, "Invalid offer." end
	for index, offer in profile.Offers do
		if offer.Id == offerId then
			table.remove(profile.Offers, index)
			EconomyService.MarkDirty(player)
			return true, "Offer declined."
		end
	end
	return false, "Offer not found."
end

function ContractService.Evaluate(player: Player, stats, rewardMultiplier: number?)
	rewardMultiplier = rewardMultiplier or 1
	local profile = EconomyService.GetProfile(player)
	if not profile then return end
	for _, contract in profile.Contracts do
		local ratios = {
			stats.CPU / math.max(contract.CPU, 1),
			stats.RAM / math.max(contract.RAM, 1),
			stats.Storage / math.max(contract.Storage, 1),
			stats.NetworkCapacity / math.max(contract.Bandwidth, 1),
			stats.Availability / math.max(contract.Availability, 0.1),
			stats.Reliability / math.max(contract.Reliability, 0.1),
		}
		local service = 1
		for _, ratio in ratios do service = math.min(service, ratio) end
		if service >= 1 then
			EconomyService.Credit(player, math.floor(contract.Reward * rewardMultiplier))
			contract.LastResult = "Paid"
			contract.ServiceScore = 100
		else
			local penalty = math.floor(contract.Penalty * math.clamp(1 - service, 0.15, 1))
			EconomyService.Charge(player, penalty)
			EconomyService.SetReputation(player, (profile.Reputation or 50) - 1)
			contract.LastResult = "Service below requirements — penalty $" .. tostring(penalty)
			contract.ServiceScore = math.floor(service * 100)
		end
	end
end

return ContractService
