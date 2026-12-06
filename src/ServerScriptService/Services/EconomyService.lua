--!strict
local EconomyService = {}
local balances: {[number]: number} = {}
local STARTING_CASH = 5000

function EconomyService.InitializePlayer(player: Player)
	balances[player.UserId] = STARTING_CASH
	player:SetAttribute("Cash", STARTING_CASH)
end

function EconomyService.GetCash(player: Player): number
	return balances[player.UserId] or 0
end

function EconomyService.TrySpend(player: Player, amount: number): (boolean, string?)
	if amount <= 0 then
		return false, "Invalid purchase amount."
	end
	local current = EconomyService.GetCash(player)
	if current < amount then
		return false, string.format("Not enough cash. Need $%d; you have $%d.", amount, current)
	end
	local nextBalance = current - amount
	balances[player.UserId] = nextBalance
	player:SetAttribute("Cash", nextBalance)
	return true, nil
end

function EconomyService.Refund(player: Player, amount: number)
	local nextBalance = EconomyService.GetCash(player) + amount
	balances[player.UserId] = nextBalance
	player:SetAttribute("Cash", nextBalance)
end

function EconomyService.RemovePlayer(player: Player)
	balances[player.UserId] = nil
end

return EconomyService
