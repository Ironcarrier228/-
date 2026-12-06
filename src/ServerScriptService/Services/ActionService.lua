--!strict
local ActionService = {}
local BuildingService
local ContractService
local ResearchService
local EmployeeService
local EconomyService
local lastAt: {[number]: number} = {}

function ActionService.Init(dependencies)
	BuildingService = dependencies.BuildingService
	ContractService = dependencies.ContractService
	ResearchService = dependencies.ResearchService
	EmployeeService = dependencies.EmployeeService
	EconomyService = dependencies.EconomyService
end

function ActionService.Handle(player: Player, action: any, payload: any)
	if player:GetAttribute("AutoBuilding") == true then return false, "Management actions are paused while Auto Build runs." end
	if typeof(action) ~= "string" then return false, "Invalid action." end
	local now = os.clock()
	if now - (lastAt[player.UserId] or 0) < 0.15 then return false, "Please wait before sending another management action." end
	lastAt[player.UserId] = now
	if action == "AcceptContract" then return ContractService.Accept(player, payload) end
	if action == "DeclineContract" then return ContractService.Decline(player, payload) end
	if action == "Research" then return ResearchService.Purchase(player, payload) end
	if action == "Hire" then return EmployeeService.Hire(player, payload) end
	if action == "Borrow" then return EconomyService.Borrow(player, payload) end
	if action == "Repay" then return EconomyService.RepayDebt(player, payload) end
	if action == "Sell" then return BuildingService.Sell(player, payload) end
	return false, "Unknown management action."
end

function ActionService.RemovePlayer(player: Player)
	lastAt[player.UserId] = nil
end

return ActionService
