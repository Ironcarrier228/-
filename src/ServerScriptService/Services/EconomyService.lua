--!strict
local EconomyService = {}
local DataService
local intervalRevenue: {[number]: number} = {}
local intervalExpenses: {[number]: number} = {}

function EconomyService.Init(dataService)
	DataService = dataService
end

function EconomyService.InitializePlayer(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	player:SetAttribute("Cash", profile.Cash)
	player:SetAttribute("Reputation", profile.Reputation)
	intervalRevenue[player.UserId] = 0
	intervalExpenses[player.UserId] = 0
end

function EconomyService.GetProfile(player: Player)
	return DataService.GetProfile(player)
end

function EconomyService.MarkDirty(player: Player)
	DataService.MarkDirty(player)
end

function EconomyService.GetCash(player: Player): number
	local profile = DataService.GetProfile(player)
	return profile and profile.Cash or 0
end

function EconomyService.TrySpend(player: Player, amount: number): (boolean, string?)
	if amount <= 0 or amount ~= amount or amount > 1e9 then return false, "Invalid transaction amount." end
	local profile = DataService.GetProfile(player)
	if not profile then return false, "Your profile is still loading." end
	if profile.Cash < amount then
		return false, string.format("Not enough cash. Need $%d; available $%d.", amount, profile.Cash)
	end
	profile.Cash -= amount
	profile.LifetimeExpenses += amount
	intervalExpenses[player.UserId] = (intervalExpenses[player.UserId] or 0) + amount
	player:SetAttribute("Cash", profile.Cash)
	DataService.MarkDirty(player)
	return true, nil
end

function EconomyService.Refund(player: Player, amount: number)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	profile.Cash += amount
	profile.LifetimeIncome += amount
	player:SetAttribute("Cash", profile.Cash)
	DataService.MarkDirty(player)
end

function EconomyService.RollbackSpend(player: Player, amount: number)
	local profile = DataService.GetProfile(player)
	if not profile or amount <= 0 then return end
	profile.Cash += amount
	profile.LifetimeExpenses = math.max(0, profile.LifetimeExpenses - amount)
	intervalExpenses[player.UserId] = math.max(0, (intervalExpenses[player.UserId] or 0) - amount)
	player:SetAttribute("Cash", profile.Cash)
	DataService.MarkDirty(player)
end

function EconomyService.Credit(player: Player, amount: number)
	local profile = DataService.GetProfile(player)
	if not profile or amount <= 0 then return end
	profile.Cash += amount
	profile.LifetimeIncome += amount
	intervalRevenue[player.UserId] = (intervalRevenue[player.UserId] or 0) + amount
	player:SetAttribute("Cash", profile.Cash)
	DataService.MarkDirty(player)
end

function EconomyService.Charge(player: Player, amount: number): number
	if amount <= 0 then return 0 end
	local profile = DataService.GetProfile(player)
	if not profile then return 0 end
	local paid = math.min(profile.Cash, amount)
	profile.Cash -= paid
	profile.LifetimeExpenses += paid
	local unpaid = amount - paid
	if unpaid > 0 then profile.Debt += unpaid end
	intervalExpenses[player.UserId] = (intervalExpenses[player.UserId] or 0) + amount
	player:SetAttribute("Cash", profile.Cash)
	DataService.MarkDirty(player)
	return unpaid
end

function EconomyService.SetReputation(player: Player, value: number)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	profile.Reputation = math.clamp(value, 0, 100)
	player:SetAttribute("Reputation", profile.Reputation)
	DataService.MarkDirty(player)
end

function EconomyService.Borrow(player: Player, amount: any)
	if typeof(amount) ~= "number" or amount < 1 or amount > 10000 or amount ~= amount then return false, "Loan amount must be between $1 and $10,000." end
	local profile = DataService.GetProfile(player)
	if not profile then return false, "Profile is not ready." end
	if profile.Debt >= 25000 then return false, "Credit limit reached." end
	local principal = math.floor(amount)
	if profile.Debt + math.ceil(principal * 1.12) > 25000 then return false, "This loan would exceed the $25,000 total credit limit." end
	profile.Debt += math.ceil(principal * 1.12)
	profile.Cash += principal
	profile.LifetimeIncome += principal
	player:SetAttribute("Cash", profile.Cash)
	DataService.MarkDirty(player)
	return true, "Borrowed $" .. tostring(principal) .. "; repayment due $" .. tostring(math.ceil(principal * 1.12)) .. "."
end

function EconomyService.RepayDebt(player: Player, amount: any)
	if typeof(amount) ~= "number" or amount <= 0 or amount ~= amount then return false, "Enter a valid repayment amount." end
	local profile = DataService.GetProfile(player)
	if not profile or profile.Debt <= 0 then return false, "There is no outstanding debt." end
	local repayment = math.floor(math.min(amount, profile.Debt))
	local paid, reason = EconomyService.TrySpend(player, repayment)
	if not paid then return false, reason or "Repayment failed." end
	profile.Debt -= repayment
	DataService.MarkDirty(player)
	return true, "Repaid $" .. tostring(repayment) .. ". Remaining debt: $" .. tostring(profile.Debt) .. "."
end

function EconomyService.ConsumeInterval(player: Player): (number, number)
	local revenue = intervalRevenue[player.UserId] or 0
	local expenses = intervalExpenses[player.UserId] or 0
	intervalRevenue[player.UserId] = 0
	intervalExpenses[player.UserId] = 0
	return revenue, expenses
end

function EconomyService.RemovePlayer(player: Player)
	intervalRevenue[player.UserId] = nil
	intervalExpenses[player.UserId] = nil
end

return EconomyService
