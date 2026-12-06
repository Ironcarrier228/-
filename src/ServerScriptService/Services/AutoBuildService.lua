--!strict
-- Builds a server-generated, budget-constrained plan through BuildingService's normal validation path.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BuildCatalog"))
local Services = script.Parent
local PowerService = require(Services:WaitForChild("PowerService"))
local CoolingService = require(Services:WaitForChild("CoolingService"))

local AutoBuildService = {}
local BuildingService
local EconomyService
local DataService
local ResearchService
local EmployeeService
local SimulationService
local progressRemote: RemoteEvent
local feedbackRemote: RemoteEvent
local previewByUserId: {[number]: any} = {}
local activeBuilds: {[number]: boolean} = {}
local activePlanState: {[number]: any} = {}
local MAX_ITEMS = 40
local PREVIEW_LIFETIME = 90

local function countItem(entries, itemId: string): number
	local count = 0
	for _, entry in entries do if entry.ItemId == itemId then count += 1 end end
	return count
end

local function ceilPositive(value: number, divisor: number): number
	return math.max(0, math.ceil((value - 1e-6) / divisor))
end

local function minimumPowerPackage(baseCapacity: number, requiredLoad: number)
	local best = nil
	for panels = 0, 6 do
		for generators = 0, 2 do
			local capacity = baseCapacity + panels * (Catalog.Items.ElectricalPanel.GridCapacity or 0) + generators * (Catalog.Items.Generator.PowerCapacity or 0)
			local load = requiredLoad + panels * (Catalog.Items.ElectricalPanel.Power or 0) + generators * (Catalog.Items.Generator.Power or 0)
			if capacity >= load * 1.05 then
				local cost = panels * Catalog.Items.ElectricalPanel.Price + generators * Catalog.Items.Generator.Price
				local objects = panels + generators
				if not best or cost < best.Cost or (cost == best.Cost and objects < best.Objects) then
					best = { Panels = panels, Generators = generators, Cost = cost, Objects = objects, Capacity = capacity, Load = load }
				end
			end
		end
	end
	return best
end

local function buildNetworkPackage(state, serverSpec, serverCount, existingEntries)
	local demand = state.NetworkLoad + (serverSpec.Network or 0) * serverCount
	local capacity = state.NetworkCapacity
	local items = {}
	local currentRouterCount = countItem(existingEntries, "Router")
	local currentSwitchCount = countItem(existingEntries, "Switch")
	local routerCount, switchCount, fiberCount = 0, 0, 0
	local router, switch, fiber = Catalog.Items.Router, Catalog.Items.Switch, Catalog.Items.FiberLink
	if currentRouterCount + currentSwitchCount == 0 and serverCount >= 3 and capacity < demand + router.NetworkCapacity then
		routerCount = 1
		capacity += router.NetworkCapacity
	end
	if countItem(existingEntries, "FiberLink") == 0 then
		fiberCount = 1
		capacity += fiber.NetworkCapacity
	end
	while capacity < demand and switchCount < 4 do
		switchCount += 1
		capacity += switch.NetworkCapacity
	end
	while capacity < demand and fiberCount < 8 do
		fiberCount += 1
		capacity += fiber.NetworkCapacity
	end
	if capacity < demand then return nil end
	for _ = 1, routerCount do table.insert(items, "Router") end
	for _ = 1, switchCount do table.insert(items, "Switch") end
	for _ = 1, fiberCount do table.insert(items, "FiberLink") end
	local cost, load, heat = 0, 0, 0
	for _, itemId in items do
		local spec = Catalog.Items[itemId]
		cost += spec.Price
		load += spec.Power or 0
		heat += math.max(0, spec.Heat or 0)
	end
	return { Items = items, Cost = cost, Load = load, Heat = heat, Capacity = capacity, Demand = demand }
end

local function supportFor(player: Player, state, serverSpec, serverCount, entries, freeRackSlots, newRackCount)
	local research = (DataService.GetProfile(player) or {}).Research or {}
	local staff = EmployeeService.GetEffects(player)
	local placedItems = BuildingService.GetPlacedItems(player)
	local basePower = PowerService.Calculate(placedItems, research)
	basePower.Capacity += staff.Power
	local baseCooling = CoolingService.Calculate(placedItems, research)
	baseCooling.Capacity += staff.Cooling
	local network = buildNetworkPackage(state, serverSpec, serverCount, entries)
	if not network then return nil end
	local serversPower = (serverSpec.Power or 0) * serverCount
	local serversHeat = math.max(0, serverSpec.Heat or 0) * serverCount
	local upsCount = if countItem(entries, "UPS") == 0 then 1 else 0
	local upsPower = upsCount * Catalog.Items.UPS.Power
	local upsHeat = upsCount * math.max(0, Catalog.Items.UPS.Heat or 0)
	local rackPower = 0
	local panelCount, generatorCount, coolingCount = 0, 0, 0
	local powerPackage = nil
	for _ = 1, 6 do
		local nonCoolingHeat = state.CoolingLoad + serversHeat + network.Heat + upsHeat
			+ panelCount * (Catalog.Items.ElectricalPanel.Heat or 0)
			+ generatorCount * (Catalog.Items.Generator.Heat or 0)
		coolingCount = ceilPositive(nonCoolingHeat - baseCooling.Capacity, Catalog.Items.CoolingUnit.CoolingCapacity)
		local coolingPower = coolingCount * Catalog.Items.CoolingUnit.Power
		local requiredLoad = basePower.Load + serversPower + network.Load + coolingPower + rackPower + upsPower
		powerPackage = minimumPowerPackage(basePower.Capacity, requiredLoad)
		if not powerPackage then return nil end
		if powerPackage.Panels == panelCount and powerPackage.Generators == generatorCount then break end
		panelCount, generatorCount = powerPackage.Panels, powerPackage.Generators
	end
	if not powerPackage then return nil end
	local powerCost = powerPackage.Cost
	local coolingCost = coolingCount * Catalog.Items.CoolingUnit.Price
	local rackCost = newRackCount * Catalog.Items.Rack.Price
	local serverCost = serverCount * serverSpec.Price
	local upsCost = upsCount * Catalog.Items.UPS.Price
	local totalCost = powerCost + coolingCost + network.Cost + upsCost + rackCost + serverCost
	local supportObjects = powerPackage.Objects + coolingCount + #network.Items + upsCount
	local newObjects = supportObjects + newRackCount + serverCount
	if state.Items + newObjects > MAX_ITEMS then return nil end
	local totalPowerLoad = basePower.Load + serversPower + network.Load + coolingCount * Catalog.Items.CoolingUnit.Power + upsPower
		+ powerPackage.Panels * Catalog.Items.ElectricalPanel.Power + powerPackage.Generators * Catalog.Items.Generator.Power
	local totalPowerCapacity = basePower.Capacity + powerPackage.Panels * Catalog.Items.ElectricalPanel.GridCapacity + powerPackage.Generators * Catalog.Items.Generator.PowerCapacity
	local totalCoolingLoad = state.CoolingLoad + serversHeat + network.Heat + upsHeat + powerPackage.Panels * Catalog.Items.ElectricalPanel.Heat + powerPackage.Generators * Catalog.Items.Generator.Heat
	local totalCoolingCapacity = baseCooling.Capacity + coolingCount * Catalog.Items.CoolingUnit.CoolingCapacity
	local totalNetworkLoad = state.NetworkLoad + (serverSpec.Network or 0) * serverCount
	return {
		ServerCount = serverCount,
		ServerSpec = serverSpec,
		NewRacks = newRackCount,
		PowerPanels = powerPackage.Panels,
		Generators = powerPackage.Generators,
		Coolers = coolingCount,
		NetworkItems = network.Items,
		NetworkCost = network.Cost,
		PowerCost = powerCost,
		CoolingCost = coolingCost,
		RackCost = rackCost,
		ServerCost = serverCost,
		TotalCost = totalCost,
		NewObjects = newObjects,
		PowerLoad = totalPowerLoad,
		PowerCapacity = totalPowerCapacity,
		CoolingLoad = totalCoolingLoad,
		CoolingCapacity = totalCoolingCapacity,
		NetworkLoad = totalNetworkLoad,
		NetworkCapacity = network.Capacity,
		Compute = math.floor(((state.RawCPU or state.CPU or 0) + serverCount * (serverSpec.CPU or 0)) * (if research.CPUOptimization then 1.12 else 1)),
		ExistingFreeSlots = freeRackSlots,
	}
end

local function materializePlan(player: Player, chosen, state)
	local steps = {}
	local reservations = {}
	local function addFloorItem(itemId: string, stage: string)
		local position, rotation = BuildingService.FindFreePosition(player, itemId, 0, reservations)
		if not position then return false end
		table.insert(steps, { ItemId = itemId, Position = position, Rotation = rotation, Stage = stage })
		table.insert(reservations, { ItemId = itemId, Position = position, Rotation = rotation })
		return true
	end
	for _ = 1, chosen.PowerPanels do if not addFloorItem("ElectricalPanel", "ELECTRICAL") then return nil end end
	for _ = 1, chosen.Generators do if not addFloorItem("Generator", "ELECTRICAL") then return nil end end
	for _ = 1, chosen.UPS or 0 do if not addFloorItem("UPS", "ELECTRICAL") then return nil end end
	for _ = 1, chosen.Coolers do if not addFloorItem("CoolingUnit", "COOLING") then return nil end end
	for _, itemId in chosen.NetworkItems do if not addFloorItem(itemId, "NETWORK") then return nil end end

	local rackAssignments = {}
	for _, rackInfo in BuildingService.GetRackInventory(player) do
		for _ = 1, rackInfo.FreeSlots do
			table.insert(rackAssignments, { Rack = rackInfo.Rack, RackId = rackInfo.RackId })
		end
	end
	for rackIndex = 1, chosen.NewRacks do
		local rackPlanId = "AUTO_RACK_" .. tostring(rackIndex)
		local position, rotation = BuildingService.FindFreePosition(player, "Rack", 0, reservations)
		if not position then return nil end
		table.insert(steps, { ItemId = "Rack", Position = position, Rotation = rotation, Stage = "RACKS", PlanId = rackPlanId })
		table.insert(reservations, { ItemId = "Rack", Position = position, Rotation = rotation })
		for _ = 1, Catalog.Items.Rack.RackSlots do table.insert(rackAssignments, { PlanId = rackPlanId }) end
	end
	for index = 1, chosen.ServerCount do
		local assignment = rackAssignments[index]
		if not assignment then return nil end
		table.insert(steps, {
			ItemId = chosen.ServerSpec.Id,
			Stage = "SERVERS",
			TargetRack = assignment.Rack,
			TargetRackPlanId = assignment.PlanId,
		})
	end
	return steps
end

local function createPlan(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then return nil, "Profile is not loaded yet." end
	local balance = EconomyService.GetCash(player)
	local state = SimulationService.GetState(player)
	local entries = BuildingService.GetPlacedItems(player)
	local rackInventory = BuildingService.GetRackInventory(player)
	local freeRackSlots = 0
	for _, rackInfo in rackInventory do freeRackSlots += rackInfo.FreeSlots end
	local reserve = if balance >= 8000 then math.max(500, math.floor(balance * 0.08)) else 0
	local spendLimit = math.max(0, balance - reserve)
	local maxNewObjects = math.max(0, MAX_ITEMS - (state.Items or 0))
	local maxServers = math.min(36, freeRackSlots + maxNewObjects)
	local candidates = {}
	for serverId, spec in Catalog.Items do
		if spec.Kind == "Server" and ResearchService.IsUnlocked(profile, spec) then
			for count = 1, maxServers do
				local newRacks = ceilPositive(count - freeRackSlots, Catalog.Items.Rack.RackSlots)
				local candidate = supportFor(player, state, spec, count, entries, freeRackSlots, newRacks)
				if candidate and candidate.TotalCost <= spendLimit and candidate.NewObjects <= maxNewObjects then
					candidate.UPS = if countItem(entries, "UPS") == 0 then 1 else 0
					candidate.ServerSpec = spec
					candidate.ServerId = serverId
					candidate.Score = count * (spec.CPU or 0)
					table.insert(candidates, candidate)
				end
			end
		end
	end
	if #candidates == 0 then
		return nil, string.format("No complete server build fits this balance. A basic rack + Entry Server starts at $%d.", Catalog.Items.Rack.Price + Catalog.Items.EntryServer.Price)
	end
	table.sort(candidates, function(a, b)
		if a.Score == b.Score then return a.TotalCost < b.TotalCost end
		return a.Score > b.Score
	end)
	local chosen, steps
	for _, candidate in candidates do
		steps = materializePlan(player, candidate, state)
		if steps then chosen = candidate; break end
	end
	if not chosen or not steps then return nil, "There is not enough clear floor space for a compatible build." end
	local planLines = {}
	local function line(name: string, count: number)
		if count > 0 then table.insert(planLines, string.format("%s × %d", name, count)) end
	end
	line("Electrical panel", chosen.PowerPanels)
	line("Backup generator", chosen.Generators)
	line("UPS backup", chosen.UPS or 0)
	line("Precision cooling", chosen.Coolers)
	local networkCounts = {}
	for _, itemId in chosen.NetworkItems do networkCounts[itemId] = (networkCounts[itemId] or 0) + 1 end
	for itemId, count in networkCounts do line(Catalog.Items[itemId].Name, count) end
	line("Server rack", chosen.NewRacks)
	line(chosen.ServerSpec.Name, chosen.ServerCount)
	local remaining = balance - chosen.TotalCost
	local token = HttpService:GenerateGUID(false)
	previewByUserId[player.UserId] = {
		Token = token,
		ExpiresAt = os.clock() + PREVIEW_LIFETIME,
		Balance = balance,
		ItemCount = state.Items or 0,
		TotalCost = chosen.TotalCost,
		Steps = steps,
		Summary = {
			CurrentCash = balance,
			EstimatedCost = chosen.TotalCost,
			RacksAdded = chosen.NewRacks,
			ServersAdded = chosen.ServerCount,
			FinalRacks = (state.Racks or 0) + chosen.NewRacks,
			FinalServers = (state.Servers or 0) + chosen.ServerCount,
			Compute = chosen.Compute,
			CoolingCost = chosen.CoolingCost,
			CoolingLoad = math.floor(chosen.CoolingLoad),
			CoolingCapacity = math.floor(chosen.CoolingCapacity),
			NetworkLoad = math.floor(chosen.NetworkLoad),
			NetworkCapacity = math.floor(chosen.NetworkCapacity),
			PowerLoad = math.floor(chosen.PowerLoad),
			PowerCapacity = math.floor(chosen.PowerCapacity),
			RemainingCash = remaining,
			ReservedCash = balance - spendLimit,
			ItemsAdded = chosen.NewObjects,
			PlanLines = planLines,
			UsesExistingRacks = freeRackSlots > 0,
		},
	}
	return table.clone(previewByUserId[player.UserId].Summary), nil, token
end

function AutoBuildService.Init(dependencies)
	BuildingService = dependencies.BuildingService
	EconomyService = dependencies.EconomyService
	DataService = dependencies.DataService
	ResearchService = dependencies.ResearchService
	EmployeeService = dependencies.EmployeeService
	SimulationService = dependencies.SimulationService
	progressRemote = dependencies.ProgressRemote
	feedbackRemote = dependencies.FeedbackRemote
end

function AutoBuildService.CreatePreview(player: Player)
	if activeBuilds[player.UserId] or player:GetAttribute("AutoBuilding") == true then return nil, "Auto Build is already running." end
	local summary, reason, token = createPlan(player)
	if not summary then return nil, reason end
	summary.Token = token
	return summary
end

local function fireProgress(player: Player, stage: string, completed: number, total: number, done: boolean?, success: boolean?, message: string?)
	progressRemote:FireClient(player, {
		Stage = stage,
		Completed = completed,
		Total = total,
		Percent = if total > 0 then math.floor(completed / total * 100) else 0,
		Done = done == true,
		Success = success,
		Message = message,
	})
end

local function rollbackUnbuilt(player: Player, buildState)
	if buildState and not buildState.RolledBack then
		local amount = buildState.Plan.TotalCost - buildState.Spent
		if amount > 0 then EconomyService.RollbackSpend(player, amount) end
		buildState.RolledBack = true
	end
end

local function runConstruction(player: Player, plan, buildState)
	local total = #plan.Steps
	local rackModels: {[string]: Model} = {}
	local stageLabels = {
		PREP = "PREPARING ROOM",
		ELECTRICAL = "INSTALLING ELECTRICAL INFRASTRUCTURE",
		COOLING = "INSTALLING COOLING SYSTEMS",
		NETWORK = "CONNECTING NETWORK INFRASTRUCTURE",
		RACKS = "INSTALLING SERVER RACKS",
		SERVERS = "MOUNTING SERVERS",
	}
	fireProgress(player, "PREPARING ROOM", 0, total, false, nil, "Verifying the existing room shell and reservations.")
	task.wait(0.35)
	for index, step in plan.Steps do
		if player.Parent == nil or buildState.Cancelled then
			rollbackUnbuilt(player, buildState)
			activeBuilds[player.UserId] = nil
			activePlanState[player.UserId] = nil
			return
		end
		local stage = stageLabels[step.Stage] or "INSTALLING INFRASTRUCTURE"
		fireProgress(player, stage, index - 1, total, false, nil, "Installing " .. Catalog.Items[step.ItemId].Name .. "...")
		local targetRack = step.TargetRack
		if step.TargetRackPlanId then targetRack = rackModels[step.TargetRackPlanId] end
		local position = step.Position
		if Catalog.Items[step.ItemId].Kind == "Server" then
			if not targetRack or not BuildingService.SetRackPanelOpen(player, targetRack, true) then
				rollbackUnbuilt(player, buildState)
				player:SetAttribute("AutoBuilding", false)
				activeBuilds[player.UserId] = nil
				activePlanState[player.UserId] = nil
				local state = SimulationService.GetState(player)
				fireProgress(player, "BUILD HALTED", index - 1, total, true, false, "Server rack disappeared or is no longer accessible.")
				feedbackRemote:FireClient(player, false, "Auto Build stopped safely; the unbuilt budget was refunded.", state)
				return
			end
			position = BuildingService.GetOpenRackSlot(player, targetRack)
			if not position then
				rollbackUnbuilt(player, buildState)
				player:SetAttribute("AutoBuilding", false)
				activeBuilds[player.UserId] = nil
				activePlanState[player.UserId] = nil
				local state = SimulationService.GetState(player)
				fireProgress(player, "BUILD HALTED", index - 1, total, true, false, "A planned server slot is no longer free.")
				feedbackRemote:FireClient(player, false, "Auto Build stopped safely; the unbuilt budget was refunded.", state)
				return
			end
		end
		local ok, message, created = BuildingService.PlacePlanned(player, step.ItemId, position, step.Rotation or 0, targetRack, true)
		if not ok then
			rollbackUnbuilt(player, buildState)
			player:SetAttribute("AutoBuilding", false)
			activeBuilds[player.UserId] = nil
			activePlanState[player.UserId] = nil
			local state = SimulationService.GetState(player)
			fireProgress(player, "BUILD HALTED", index - 1, total, true, false, message)
			feedbackRemote:FireClient(player, false, "Auto Build stopped safely; the unbuilt budget was refunded.", state)
			return
		end
		buildState.Spent += Catalog.Items[step.ItemId].Price
		if step.PlanId and created and created:IsA("Model") then rackModels[step.PlanId] = created end
		if step.Stage == "RACKS" and created and created:IsA("Model") then
			BuildingService.SetRackPanelOpen(player, created, true)
		end
		fireProgress(player, stage, index, total, false, nil, message)
		task.wait(0.28)
	end
	if player.Parent == nil or buildState.Cancelled then
		rollbackUnbuilt(player, buildState)
		activeBuilds[player.UserId] = nil
		activePlanState[player.UserId] = nil
		return
	end
	fireProgress(player, "VALIDATING SYSTEMS", total, total, false, nil, "Checking electrical, cooling, network and server capacity.")
	local state = SimulationService.GetState(player)
	local compatible = state.PowerLoad <= state.PowerCapacity and state.CoolingLoad <= state.CoolingCapacity and state.NetworkLoad <= state.NetworkCapacity
	player:SetAttribute("AutoBuilding", false)
	activeBuilds[player.UserId] = nil
	activePlanState[player.UserId] = nil
	local message = if compatible then "Auto Build complete. Infrastructure checks passed." else "Auto Build complete with a constraint warning; review Infrastructure telemetry."
	fireProgress(player, "COMPLETE", total, total, true, compatible, message)
	feedbackRemote:FireClient(player, compatible, message, state)
end

function AutoBuildService.Confirm(player: Player, token: any)
	if activeBuilds[player.UserId] or player:GetAttribute("AutoBuilding") == true then return false, "Auto Build is already running." end
	if typeof(token) ~= "string" then return false, "Invalid build confirmation." end
	local plan = previewByUserId[player.UserId]
	if not plan or plan.Token ~= token or os.clock() > plan.ExpiresAt then return false, "Build estimate expired; request a new configuration." end
	if EconomyService.GetCash(player) ~= plan.Balance or #((DataService.GetProfile(player) or {}).Items or {}) ~= plan.ItemCount then
		previewByUserId[player.UserId] = nil
		return false, "Cash or facility changed since the estimate. Request a fresh configuration."
	end
	if plan.TotalCost <= 0 or EconomyService.GetCash(player) < plan.TotalCost then return false, "Insufficient cash for this construction plan." end
	local paid, reason = EconomyService.TrySpend(player, plan.TotalCost)
	if not paid then return false, reason or "Could not reserve the construction budget." end
	previewByUserId[player.UserId] = nil
	activeBuilds[player.UserId] = true
	player:SetAttribute("AutoBuilding", true)
	local buildState = { Plan = plan, Spent = 0, RolledBack = false, Cancelled = false }
	activePlanState[player.UserId] = buildState
	task.spawn(runConstruction, player, plan, buildState)
	return true, "Construction started."
end

function AutoBuildService.RemovePlayer(player: Player)
	previewByUserId[player.UserId] = nil
	local buildState = activePlanState[player.UserId]
	if buildState then
		buildState.Cancelled = true
		rollbackUnbuilt(player, buildState)
		player:SetAttribute("AutoBuilding", false)
	end
	activeBuilds[player.UserId] = nil
end

return AutoBuildService
