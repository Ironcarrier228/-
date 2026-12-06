--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BuildCatalog"))
local PowerService = require(script.Parent:WaitForChild("PowerService"))
local CoolingService = require(script.Parent:WaitForChild("CoolingService"))
local NetworkService = require(script.Parent:WaitForChild("NetworkService"))

local SimulationService = {}
local BuildingService
local EconomyService
local ContractService
local ResearchService
local EmployeeService
local EventService
local DataService
local billingDue: {[number]: number} = {}
local intervalTotals: {[number]: {Revenue: number, Expenses: number}} = {}
local lastStats: {[number]: any} = {}

function SimulationService.Init(dependencies)
	BuildingService = dependencies.BuildingService
	EconomyService = dependencies.EconomyService
	ContractService = dependencies.ContractService
	ResearchService = dependencies.ResearchService
	EmployeeService = dependencies.EmployeeService
	EventService = dependencies.EventService
	DataService = dependencies.DataService
end

function SimulationService.GetState(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then return BuildingService.GetBasicState(player) end
	local entries = BuildingService.GetPlacedItems(player)
	local research = profile.Research
	local staff = EmployeeService.GetEffects(player)
	local event = EventService.Tick(player, os.clock())
	local power = PowerService.Calculate(entries, research)
	power.Capacity += staff.Power
	if event and event.GridMultiplier then
		local batterySupport = math.min(power.BackupCapacity, math.max(0, power.Load - power.Capacity))
		power.Capacity = power.Capacity * event.GridMultiplier + batterySupport
	end
	power.Efficiency = if power.Load <= power.Capacity then 1 else math.clamp(power.Capacity / math.max(power.Load, 1), 0, 1)
	power.Utilization = if power.Capacity > 0 then power.Load / power.Capacity else 1

	local cooling = CoolingService.Calculate(entries, research)
	cooling.Capacity += staff.Cooling
	if event and event.AmbientDelta then cooling.Temperature += event.AmbientDelta end
	cooling.Efficiency = if cooling.Temperature <= 30 then 1 else math.clamp(1 - (cooling.Temperature - 30) * 0.035, 0.35, 1)
	cooling.Status = if cooling.Temperature >= 45 then "CRITICAL" elseif cooling.Temperature >= 35 then "HOT" else "NORMAL"

	local network = NetworkService.Calculate(entries, research)
	network.Capacity += staff.Network
	network.Efficiency = if network.Demand <= network.Capacity then 1 else math.clamp(network.Capacity / math.max(network.Demand, 1), 0, 1)
	network.Utilization = if network.Capacity > 0 then network.Demand / network.Capacity else 1
	network.LatencyMs = math.floor(5 + network.Utilization * 20 + math.max(0, network.Demand - network.Capacity) * 0.01)

	local cpu, ram, storage, rawCPU = 0, 0, 0, 0
	local reliabilitySum, serverCount = 0, 0
	local serverCountTotal, rackCount = 0, 0
	for _, entry in entries do
		local spec = entry.Spec
		if spec.Kind == "Server" then
			serverCount += 1
			rawCPU += spec.CPU or 0
			ram += spec.RAM or 0
			storage += spec.Storage or 0
			reliabilitySum += spec.Reliability or 0.9
			local serverTemperature = cooling.Temperature + math.max(0, spec.Heat or 0) * 0.002
			local model = entry.Instance
			model:SetAttribute("TemperatureC", math.floor(serverTemperature * 10) / 10)
			local body = model:FindFirstChild("Body")
			local readout = body and body:FindFirstChild("TemperatureReadout")
			local readoutText = readout and readout:FindFirstChild("ReadoutText")
			local statusLight = model:FindFirstChild("StatusLight")
			local indicator = if serverTemperature >= 40 then Color3.fromRGB(250, 106, 110) elseif serverTemperature >= 34 then Color3.fromRGB(242, 190, 83) else Color3.fromRGB(89, 213, 160)
			if readoutText and readoutText:IsA("TextLabel") then
				readoutText.Text = string.format("TEMP %.1f°C", serverTemperature)
				readoutText.TextColor3 = indicator
			end
			if statusLight and statusLight:IsA("BasePart") then statusLight.Color = indicator end
		end
		if spec.Kind == "Rack" then rackCount += 1 end
	end
	local techBoost = if research.CPUOptimization then 1.12 else 1
	cpu = rawCPU * power.Efficiency * cooling.Efficiency * techBoost
	local resourceFactor = power.Efficiency * cooling.Efficiency
	ram *= resourceFactor
	storage *= resourceFactor
	local reliability = if serverCount > 0 then reliabilitySum / serverCount else 0.92
	if research.ServerReliability then reliability += 0.015 end
	reliability = math.clamp(reliability + staff.Reliability + staff.Maintenance, 0, 0.999)
	local availability = reliability * power.Efficiency * cooling.Efficiency * network.Efficiency
	local stats = {
		Cash = profile.Cash,
		Reputation = profile.Reputation,
		Debt = profile.Debt,
		Racks = rackCount,
		Servers = serverCount,
		Items = #entries,
		MaxItems = 40,
		CPU = math.floor(cpu),
		RawCPU = rawCPU,
		RAM = math.floor(ram),
		Storage = math.floor(storage),
		Capacity = math.floor(cpu),
		PowerLoad = power.Load,
		PowerCapacity = power.Capacity,
		BackupCapacity = power.BackupCapacity,
		PowerEfficiency = power.Efficiency,
		PowerUtilization = power.Utilization,
		CoolingLoad = cooling.Heat,
		CoolingCapacity = cooling.Capacity,
		Temperature = math.floor(cooling.Temperature * 10) / 10,
		CoolingStatus = cooling.Status,
		NetworkCapacity = network.Capacity,
		NetworkLoad = network.Demand,
		NetworkUtilization = network.Utilization,
		Latency = network.LatencyMs,
		Reliability = reliability,
		Availability = availability,
		Revenue = (intervalTotals[player.UserId] and intervalTotals[player.UserId].Revenue) or 0,
		Expenses = (intervalTotals[player.UserId] and intervalTotals[player.UserId].Expenses) or 0,
		Contracts = profile.Contracts,
		Offers = ContractService.EnsureOffers(player),
		Research = ResearchService.List(player),
		Employees = EmployeeService.List(player),
		Event = event,
		EventLog = profile.EventLog,
		PersistenceMode = player:GetAttribute("PersistenceMode") or "Loading",
		PlotName = player:GetAttribute("PlotName") or "Unassigned",
	}
	lastStats[player.UserId] = stats
	return stats
end

function SimulationService.TickPlayer(player: Player, now: number)
	if not DataService.GetProfile(player) then return end
	local state = SimulationService.GetState(player)
	local due = billingDue[player.UserId] or (now + 30)
	if now < due then return end
	billingDue[player.UserId] = now + 30
	local event = state.Event
	local energyMultiplier = if event and event.EnergyMultiplier then event.EnergyMultiplier else 1
	local energyRate = if DataService.GetProfile(player).Research.EnergyEfficiency then 0.85 else 1
	local electricity = math.ceil((state.PowerLoad / 1000) * 3 * energyRate * energyMultiplier)
	local payroll = EmployeeService.GetEffects(player).Payroll
	local maintenanceDiscount = math.min(0.5, (DataService.GetProfile(player).Employees.MaintenanceTechnician or 0) * 0.08)
	local maintenance = math.ceil(state.Items * 4 * (1 - maintenanceDiscount))
	local totalExpenses = electricity + payroll + maintenance
	local cashBefore = EconomyService.GetCash(player)
	EconomyService.Charge(player, totalExpenses)
	local marketMultiplier = if event and event.ContractMultiplier then event.ContractMultiplier else 1
	ContractService.Evaluate(player, state, marketMultiplier)
	local cashAfter = EconomyService.GetCash(player)
	local previous = intervalTotals[player.UserId] or { Revenue = 0, Expenses = 0 }
	intervalTotals[player.UserId] = {
		Revenue = cashAfter > cashBefore - totalExpenses and (cashAfter - cashBefore + totalExpenses) or 0,
		Expenses = totalExpenses + math.max(0, cashBefore - totalExpenses - cashAfter),
	}
	player:SetAttribute("PowerLoad", state.PowerLoad)
	player:SetAttribute("Temperature", state.Temperature)
	player:SetAttribute("Availability", state.Availability)
end

function SimulationService.Start()
	task.spawn(function()
		while true do
			task.wait(5)
			local now = os.clock()
			for _, player in game:GetService("Players"):GetPlayers() do
				task.spawn(SimulationService.TickPlayer, player, now)
			end
		end
	end)
end

function SimulationService.RemovePlayer(player: Player)
	billingDue[player.UserId] = nil
	intervalTotals[player.UserId] = nil
	lastStats[player.UserId] = nil
end

return SimulationService
